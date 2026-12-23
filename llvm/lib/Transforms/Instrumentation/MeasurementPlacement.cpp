//===- MeasurementPlacement.cpp - Place measurement accumulator adds ------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "llvm/Transforms/Instrumentation/MeasurementPlacement.h"
#include "llvm/ADT/MapVector.h"
#include "llvm/ADT/SmallPtrSet.h"
#include "llvm/Analysis/LoopInfo.h"
#include "llvm/Analysis/ScalarEvolution.h"
#include "llvm/Analysis/TargetLibraryInfo.h"
#include "llvm/Analysis/TargetTransformInfo.h"
#include "llvm/Analysis/ValueTracking.h"
#include "llvm/IR/Constants.h"
#include "llvm/IR/Dominators.h"
#include "llvm/IR/GlobalVariable.h"
#include "llvm/IR/IRBuilder.h"
#include "llvm/IR/InstIterator.h"
#include "llvm/IR/IntrinsicInst.h"
#include "llvm/IR/Metadata.h"
#include "llvm/Transforms/Utils/LowerMemIntrinsics.h"
#include "llvm/Transforms/Utils/ScalarEvolutionExpander.h"

using namespace llvm;

namespace {

constexpr StringLiteral BlockCostKind = "measurement.block_cost";
constexpr StringLiteral ByteCostKind = "measurement.byte_cost";

enum LibcOperand : unsigned {
  LibcDestOperand,
  LibcSourceOperand,
  LibcLengthOperand
};

enum CostOperand : unsigned { AccumulatorOperand, FirstCostOperand };

enum MoveCost : unsigned { ForwardCost, BackwardCost, NumMoveCosts };

using AccumulatorCosts = MapVector<GlobalVariable *, uint64_t>;
using AccumulatorCostTuples =
    MapVector<GlobalVariable *, SmallVector<uint64_t, NumMoveCosts>>;

struct LoopAdd {
  BasicBlock *Preheader;
  GlobalVariable *Accumulator;
  const SCEV *Amount;
};

std::optional<AccumulatorCostTuples>
readCostTuples(const MDNode &Node, const Instruction &I, StringRef KindName,
               ArrayRef<StringRef> CostNames) {
  const DataLayout &DL = I.getDataLayout();
  Type *I64 = Type::getInt64Ty(I.getContext());
  auto Malformed = [&] {
    std::string Costs;
    for (StringRef Name : CostNames)
      Costs += (Twine(", i64 <") + Name + ">").str();
    I.getContext().emitError(&I, Twine("!") + KindName +
                                     " must be !{ptr <64-bit accumulator>" +
                                     Costs +
                                     ", ...} with each accumulator at most once");
    return std::nullopt;
  };
  unsigned Width = FirstCostOperand + CostNames.size();
  unsigned Count = Node.getNumOperands();
  if (Count == 0 || Count % Width)
    return Malformed();
  AccumulatorCostTuples Costs;
  for (unsigned Tuple = 0; Tuple != Count; Tuple += Width) {
    auto *Accumulator = mdconst::dyn_extract_or_null<GlobalVariable>(
        Node.getOperand(Tuple + AccumulatorOperand));
    if (!Accumulator || DL.getTypeStoreSize(Accumulator->getValueType()) !=
                            DL.getTypeStoreSize(I64))
      return Malformed();
    SmallVector<uint64_t, NumMoveCosts> Values;
    for (unsigned Index = 0; Index != CostNames.size(); ++Index) {
      auto *Cost = mdconst::dyn_extract_or_null<ConstantInt>(
          Node.getOperand(Tuple + FirstCostOperand + Index));
      if (!Cost || Cost->getType() != I64)
        return Malformed();
      Values.push_back(Cost->getZExtValue());
    }
    if (!Costs.insert({Accumulator, std::move(Values)}).second)
      return Malformed();
  }
  return Costs;
}

std::optional<AccumulatorCosts> readBlockCosts(const BasicBlock &BB) {
  const Instruction &Term = *BB.getTerminator();
  const MDNode *Node = Term.getMetadata(BlockCostKind);
  if (!Node)
    return std::nullopt;
  std::optional<AccumulatorCostTuples> Tuples =
      readCostTuples(*Node, Term, BlockCostKind, {"cost"});
  if (!Tuples)
    return std::nullopt;
  AccumulatorCosts Costs;
  for (auto &[Accumulator, Values] : *Tuples)
    Costs.insert({Accumulator, Values.front()});
  return Costs;
}

bool completesEveryIteration(const Loop &L) {
  for (const BasicBlock *BB : L.blocks())
    for (const Instruction &I : *BB)
      if (!isGuaranteedToTransferExecutionToSuccessor(&I))
        return false;
  return true;
}

const SCEV *singlePathTrips(const Loop &L, ScalarEvolution &SE,
                            const DominatorTree &DT,
                            const SCEVExpander &Expander) {
  BasicBlock *Latch = L.getLoopLatch();
  BasicBlock *Preheader = L.getLoopPreheader();
  if (!L.isInnermost() || !Latch || !Preheader ||
      L.getExitingBlock() != Latch || !completesEveryIteration(L))
    return nullptr;
  for (const BasicBlock *BB : L.blocks())
    if (!DT.dominates(BB, Latch))
      return nullptr;
  const SCEV *Taken = SE.getExitCount(&L, Latch, ScalarEvolution::Exact);
  if (isa<SCEVCouldNotCompute>(Taken))
    return nullptr;
  Type *I64 = Type::getInt64Ty(L.getHeader()->getContext());
  const SCEV *Trips = SE.getAddExpr(SE.getTruncateOrZeroExtend(Taken, I64),
                                    SE.getOne(I64));
  if (!Expander.isSafeToExpandAt(Trips, Preheader->getTerminator()))
    return nullptr;
  return Trips;
}

struct ByteCall {
  Value *Length;
  std::optional<std::pair<Value *, Value *>> MoveSourceDest;
};

std::optional<ByteCall> byteCall(CallBase &Call, const TargetLibraryInfo &TLI) {
  if (auto *Move = dyn_cast<MemMoveInst>(&Call))
    return ByteCall{Move->getLength(),
                    std::pair(Move->getRawSource(), Move->getRawDest())};
  if (auto *Mem = dyn_cast<MemIntrinsic>(&Call))
    return ByteCall{Mem->getLength(), std::nullopt};
  LibFunc Func;
  if (!TLI.getLibFunc(Call, Func))
    return std::nullopt;
  switch (Func) {
  case LibFunc_memmove:
    return ByteCall{Call.getArgOperand(LibcLengthOperand),
                    std::pair(Call.getArgOperand(LibcSourceOperand),
                              Call.getArgOperand(LibcDestOperand))};
  case LibFunc_memcpy:
  case LibFunc_memset:
  case LibFunc_memcmp:
  case LibFunc_bcmp:
    return ByteCall{Call.getArgOperand(LibcLengthOperand), std::nullopt};
  default:
    return std::nullopt;
  }
}

void addToAccumulator(Instruction *InsertPt, GlobalVariable *Accumulator,
                      Value *Amount) {
  IRBuilder<> B(InsertPt);
  const DataLayout &DL = InsertPt->getDataLayout();
  Value *Ptr = Accumulator;
  if (Accumulator->isThreadLocal())
    Ptr = B.CreateThreadLocalAddress(Accumulator);
  Align Alignment = Accumulator->getPointerAlignment(DL);
  Value *Old = B.CreateAlignedLoad(B.getInt64Ty(), Ptr, Alignment);
  B.CreateAlignedStore(B.CreateAdd(Old, Amount), Ptr, Alignment);
}

} // namespace

PreservedAnalyses MeasurementPlacementPass::run(Function &F,
                                                FunctionAnalysisManager &AM) {
  unsigned Kind = F.getContext().getMDKindID(BlockCostKind);
  unsigned ByteKind = F.getContext().getMDKindID(ByteCostKind);
  auto &TLI = AM.getResult<TargetLibraryAnalysis>(F);
  MapVector<BasicBlock *, AccumulatorCosts> Costs;
  SmallVector<std::tuple<Instruction *, ByteCall, AccumulatorCostTuples>>
      ByteCosts;
  for (BasicBlock &BB : F) {
    if (std::optional<AccumulatorCosts> BlockCosts = readBlockCosts(BB))
      Costs.insert({&BB, std::move(*BlockCosts)});
    for (Instruction &I : BB) {
      const MDNode *Node = I.getMetadata(ByteKind);
      if (!Node)
        continue;
      auto *CB = dyn_cast<CallBase>(&I);
      std::optional<ByteCall> Call = CB ? byteCall(*CB, TLI) : std::nullopt;
      if (!Call) {
        F.getContext().emitError(&I, Twine("!") + ByteCostKind +
                                         " is only valid on memcpy, memmove, "
                                         "memset, memcmp and bcmp calls");
        continue;
      }
      std::optional<AccumulatorCostTuples> PerByte =
          Call->MoveSourceDest
              ? readCostTuples(*Node, I, ByteCostKind,
                               {"forward cost", "backward cost"})
              : readCostTuples(*Node, I, ByteCostKind, {"cost"});
      if (PerByte)
        ByteCosts.push_back({&I, *Call, std::move(*PerByte)});
    }
  }
  if (Costs.empty() && ByteCosts.empty())
    return PreservedAnalyses::all();

  for (Instruction &I : instructions(F))
    I.setMetadata(ByteKind, nullptr);
  auto &TTI = AM.getResult<TargetIRAnalysis>(F);
  for (auto &[Call, Info, PerByte] : ByteCosts) {
    auto IsZero = [](uint64_t Cost) { return !Cost; };
    if (all_of(PerByte,
               [&](const auto &Entry) { return all_of(Entry.second, IsZero); }))
      continue;
    IRBuilder<> B(Call);
    Value *Bytes = B.CreateZExtOrTrunc(Info.Length, B.getInt64Ty());
    Value *Backward =
        Info.MoveSourceDest
            ? createMemMoveCopiesBackward(B, Info.MoveSourceDest->first,
                                          Info.MoveSourceDest->second, TTI)
            : nullptr;
    for (auto &[Accumulator, Values] : PerByte) {
      if (all_of(Values, IsZero))
        continue;
      Value *Cost = B.getInt64(Values[ForwardCost]);
      if (Backward)
        Cost = B.CreateSelect(Backward, B.getInt64(Values[BackwardCost]), Cost);
      addToAccumulator(Call, Accumulator, B.CreateMul(Bytes, Cost));
    }
  }

  auto &LI = AM.getResult<LoopAnalysis>(F);
  auto &SE = AM.getResult<ScalarEvolutionAnalysis>(F);
  auto &DT = AM.getResult<DominatorTreeAnalysis>(F);

  SCEVExpander Expander(SE, "measurement");
  SmallPtrSet<const BasicBlock *, 16> Hoisted;
  SmallVector<LoopAdd> LoopAdds;
  for (Loop *L : LI.getLoopsInPreorder()) {
    const SCEV *Trips = singlePathTrips(*L, SE, DT, Expander);
    if (!Trips)
      continue;
    AccumulatorCosts Body;
    for (BasicBlock *BB : L->blocks()) {
      Hoisted.insert(BB);
      auto It = Costs.find(BB);
      if (It != Costs.end())
        for (auto [Accumulator, Cost] : It->second)
          Body[Accumulator] += Cost;
    }
    Type *I64 = Type::getInt64Ty(F.getContext());
    for (auto [Accumulator, Cost] : Body)
      if (Cost)
        LoopAdds.push_back({L->getLoopPreheader(), Accumulator,
                            SE.getMulExpr(Trips, SE.getConstant(I64, Cost))});
  }

  SmallVector<std::pair<LoopAdd, Value *>> Amounts;
  for (const LoopAdd &Add : LoopAdds)
    Amounts.push_back(
        {Add, Expander.expandCodeFor(Add.Amount, Add.Amount->getType(),
                                     Add.Preheader->getTerminator())});

  for (auto &[BB, BlockCosts] : Costs) {
    BB->getTerminator()->setMetadata(Kind, nullptr);
    if (Hoisted.contains(BB) ||
        all_of(BlockCosts, [](const auto &Entry) { return !Entry.second; }))
      continue;
    BasicBlock::iterator InsertPt = BB->getFirstInsertionPt();
    if (InsertPt == BB->end()) {
      F.getContext().emitError(BB->getTerminator(),
                               Twine("block with !") + BlockCostKind +
                                   " has no insertion point");
      continue;
    }
    for (auto [Accumulator, Cost] : BlockCosts)
      if (Cost)
        addToAccumulator(&*InsertPt, Accumulator,
                         ConstantInt::get(Type::getInt64Ty(F.getContext()),
                                          Cost));
  }
  for (auto &[Add, Amount] : Amounts)
    addToAccumulator(Add.Preheader->getTerminator(), Add.Accumulator, Amount);

  PreservedAnalyses PA;
  PA.preserveSet<CFGAnalyses>();
  return PA;
}
