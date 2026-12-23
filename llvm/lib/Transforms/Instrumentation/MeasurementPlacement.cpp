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
#include "llvm/Analysis/ValueTracking.h"
#include "llvm/IR/Constants.h"
#include "llvm/IR/Dominators.h"
#include "llvm/IR/GlobalVariable.h"
#include "llvm/IR/IRBuilder.h"
#include "llvm/IR/IntrinsicInst.h"
#include "llvm/IR/Metadata.h"
#include "llvm/Transforms/Utils/ScalarEvolutionExpander.h"

using namespace llvm;

namespace {

constexpr StringLiteral BlockCostKind = "measurement.block_cost";
constexpr StringLiteral ByteCostKind = "measurement.byte_cost";

enum LibcLengthOperand : unsigned { LibcLengthOperandNo = 2 };

enum BlockCostOperand : unsigned { AccumulatorOperand, CostOperand, NumOperands };

using AccumulatorCosts = MapVector<GlobalVariable *, uint64_t>;

struct LoopAdd {
  BasicBlock *Preheader;
  GlobalVariable *Accumulator;
  const SCEV *Amount;
};

std::optional<AccumulatorCosts> readCosts(const Instruction &I,
                                          StringRef KindName) {
  const MDNode *Node = I.getMetadata(KindName);
  if (!Node)
    return std::nullopt;
  const DataLayout &DL = I.getDataLayout();
  Type *I64 = Type::getInt64Ty(I.getContext());
  auto Malformed = [&] {
    I.getContext().emitError(
        &I, Twine("!") + KindName +
                " must be !{ptr <64-bit accumulator>, i64 <cost>, ...} "
                "with each accumulator at most once");
    return std::nullopt;
  };
  unsigned Count = Node->getNumOperands();
  if (Count == 0 || Count % NumOperands)
    return Malformed();
  AccumulatorCosts Costs;
  for (unsigned Pair = 0; Pair != Count; Pair += NumOperands) {
    auto *Accumulator = mdconst::dyn_extract_or_null<GlobalVariable>(
        Node->getOperand(Pair + AccumulatorOperand));
    auto *Cost = mdconst::dyn_extract_or_null<ConstantInt>(
        Node->getOperand(Pair + CostOperand));
    if (!Accumulator || !Cost || Cost->getType() != I64 ||
        DL.getTypeStoreSize(Accumulator->getValueType()) !=
            DL.getTypeStoreSize(I64) ||
        !Costs.insert({Accumulator, Cost->getZExtValue()}).second)
      return Malformed();
  }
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

Value *byteLength(CallBase &Call, const TargetLibraryInfo &TLI) {
  if (auto *Mem = dyn_cast<MemIntrinsic>(&Call))
    return Mem->getLength();
  LibFunc Func;
  if (TLI.getLibFunc(Call, Func) &&
      is_contained({LibFunc_memcpy, LibFunc_memmove, LibFunc_memset,
                    LibFunc_memcmp, LibFunc_bcmp},
                   Func))
    return Call.getArgOperand(LibcLengthOperandNo);
  return nullptr;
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
  MapVector<BasicBlock *, AccumulatorCosts> Costs;
  MapVector<Instruction *, AccumulatorCosts> ByteCosts;
  for (BasicBlock &BB : F) {
    if (std::optional<AccumulatorCosts> BlockCosts =
            readCosts(*BB.getTerminator(), BlockCostKind))
      Costs.insert({&BB, std::move(*BlockCosts)});
    for (Instruction &I : BB)
      if (std::optional<AccumulatorCosts> PerByte = readCosts(I, ByteCostKind))
        ByteCosts.insert({&I, std::move(*PerByte)});
  }
  if (Costs.empty() && ByteCosts.empty())
    return PreservedAnalyses::all();

  auto &TLI = AM.getResult<TargetLibraryAnalysis>(F);
  for (auto &[Call, PerByte] : ByteCosts) {
    Call->setMetadata(ByteKind, nullptr);
    auto *CB = dyn_cast<CallBase>(Call);
    Value *Length = CB ? byteLength(*CB, TLI) : nullptr;
    if (!Length) {
      F.getContext().emitError(Call, Twine("!") + ByteCostKind +
                                         " is only valid on memcpy, memmove, "
                                         "memset, memcmp and bcmp calls");
      continue;
    }
    IRBuilder<> B(Call);
    Value *Bytes = B.CreateZExtOrTrunc(Length, B.getInt64Ty());
    for (auto [Accumulator, Cost] : PerByte)
      if (Cost)
        addToAccumulator(Call, Accumulator,
                         B.CreateMul(Bytes, B.getInt64(Cost)));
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
