//===- MeasurementPlacement.cpp - Place measurement accumulator adds ------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "llvm/Transforms/Instrumentation/MeasurementPlacement.h"
#include "llvm/ADT/MapVector.h"
#include "llvm/ADT/SetVector.h"
#include "llvm/ADT/SmallPtrSet.h"
#include "llvm/ADT/StringExtras.h"
#include "llvm/Analysis/LoopInfo.h"
#include "llvm/Analysis/OptimizationRemarkEmitter.h"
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
#include "llvm/IR/Module.h"
#include "llvm/IR/PatternMatch.h"
#include "llvm/Support/raw_ostream.h"
#include "llvm/Transforms/Utils/LowerMemIntrinsics.h"
#include "llvm/Transforms/Utils/ScalarEvolutionExpander.h"

using namespace llvm;

namespace {

constexpr StringLiteral BlockCostKind = "measurement.block_cost";
constexpr StringLiteral ByteCostKind = "measurement.byte_cost";
constexpr char PassName[] = "measurement-placement";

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

using Origin = std::tuple<const Metadata *, const Metadata *, const Metadata *>;
using Origins = SetVector<Origin>;

struct LoopAdd {
  const Loop *L;
  GlobalVariable *Accumulator;
  const SCEV *Trips;
  uint64_t Cost;
  const SCEV *Amount;
  Origins Covered;
};

void addOrigins(const Instruction &I, Origins &Covered) {
  const MDNode *Records = I.getMetadata(LLVMContext::MD_measurement);
  if (!Records)
    return;
  for (const MDOperand &Op : Records->operands()) {
    const auto *Record = cast<MDTuple>(Op.get());
    Covered.insert(
        {Record->getOperand(0), Record->getOperand(1), Record->getOperand(2)});
  }
}

void addOrigins(const BasicBlock &BB, Origins &Covered) {
  for (const Instruction &I : BB)
    addOrigins(I, Covered);
}

void printId(raw_ostream &OS, const Metadata *ID) {
  mdconst::extract<ConstantInt>(ID)->getValue().print(OS, /*isSigned=*/false);
}

std::string originText(const Origin &O) {
  auto [Instance, Region, Context] = O;
  std::string Text;
  raw_string_ostream OS(Text);
  printId(OS, Instance);
  OS << '/';
  printId(OS, Region);
  OS << '/';
  ListSeparator LS(",");
  for (const MDOperand &Frame : cast<MDTuple>(Context)->operands()) {
    const auto *Pair = cast<MDTuple>(Frame.get());
    OS << LS;
    printId(OS, Pair->getOperand(0));
    OS << ':';
    printId(OS, Pair->getOperand(1));
  }
  return Text;
}

DebugLoc firstLoc(const BasicBlock &BB) {
  for (const Instruction &I : BB)
    if (DebugLoc Loc = I.getDebugLoc())
      return Loc;
  return DebugLoc();
}

void remarkAdd(OptimizationRemarkEmitter &ORE, const DebugLoc &Loc,
               const BasicBlock *BB, const GlobalVariable *Accumulator,
               StringRef Kind, StringRef K, const Origins &Covered) {
  ORE.emit([&] {
    OptimizationRemark Remark(PassName, "PlacedAdd", Loc, BB);
    Remark << ore::NV("GUID", BB->getParent()->getGUID())
           << ore::NV("Accumulator", Accumulator->getName())
           << ore::NV("Kind", Kind) << ore::NV("K", K);
    for (const Origin &O : Covered)
      Remark << ore::NV("Origin", originText(O));
    return Remark;
  });
}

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

std::optional<MeasurementByteCall>
llvm::getMeasurementByteCall(CallBase &Call, const TargetLibraryInfo &TLI) {
  if (auto *Copy = dyn_cast<MemCpyInst>(&Call))
    return MeasurementByteCall{MeasurementByteCall::Copy, Copy->getLength(),
                               Copy->getRawSource(), Copy->getRawDest()};
  if (auto *Move = dyn_cast<MemMoveInst>(&Call))
    return MeasurementByteCall{MeasurementByteCall::Move, Move->getLength(),
                               Move->getRawSource(), Move->getRawDest()};
  if (auto *Set = dyn_cast<MemSetInst>(&Call))
    return MeasurementByteCall{MeasurementByteCall::Set, Set->getLength(),
                               nullptr, Set->getRawDest()};
  if (auto *Pattern = dyn_cast<MemSetPatternInst>(&Call))
    return MeasurementByteCall{MeasurementByteCall::SetPattern,
                               Pattern->getLength(), nullptr,
                               Pattern->getRawDest()};
  LibFunc Func;
  if (!TLI.getLibFunc(Call, Func))
    return std::nullopt;
  auto LibcCall = [&](MeasurementByteCall::KindTy Kind) {
    Value *Source = Kind == MeasurementByteCall::Set
                        ? nullptr
                        : Call.getArgOperand(LibcSourceOperand);
    return MeasurementByteCall{Kind, Call.getArgOperand(LibcLengthOperand),
                               Source, Call.getArgOperand(LibcDestOperand)};
  };
  switch (Func) {
  case LibFunc_memcpy:
    return LibcCall(MeasurementByteCall::Copy);
  case LibFunc_memmove:
    return LibcCall(MeasurementByteCall::Move);
  case LibFunc_memset:
    return LibcCall(MeasurementByteCall::Set);
  case LibFunc_memcmp:
  case LibFunc_bcmp:
    return LibcCall(MeasurementByteCall::Compare);
  default:
    return std::nullopt;
  }
}

namespace {

enum ByteLoopArg : unsigned { LoopDestArg, LoopSourceArg, LoopLengthArg };
enum PatternLoopArg : unsigned {
  PatternDestArg,
  PatternValueArg,
  PatternLengthArg
};

Function *createByteFunction(Module &M, StringRef Name) {
  LLVMContext &Ctx = M.getContext();
  Type *Ptr = PointerType::getUnqual(Ctx);
  Type *Length = M.getDataLayout().getIntPtrType(Ctx);
  auto *F = Function::Create(
      FunctionType::get(Type::getVoidTy(Ctx), {Ptr, Ptr, Length}, false),
      GlobalValue::InternalLinkage, Name, M);
  BasicBlock::Create(Ctx, "entry", F);
  return F;
}

Expected<MeasurementByteLoop> unitLoop(Function &F, BasicBlock *Within,
                                       Type *Unit) {
  DominatorTree DT(F);
  LoopInfo LI(DT);
  SmallVector<Loop *, 1> Loops;
  for (Loop *L : LI)
    if (!Within || DT.dominates(Within, L->getHeader()))
      Loops.push_back(L);
  if (Loops.size() != 1)
    return createStringError("the byte loop of " + F.getName() + " has " +
                             Twine(Loops.size()) + " loops, expected one");
  MeasurementByteLoop Result{&F, {}};
  for (BasicBlock *BB : Loops.front()->blocks()) {
    for (Instruction &I : *BB)
      if ((isa<LoadInst>(I) || isa<StoreInst>(I)) &&
          getLoadStoreType(&I) != Unit) {
        std::string UnitName;
        raw_string_ostream(UnitName) << *Unit;
        return createStringError("the loop of " + F.getName() +
                                 " accesses a type other than " + UnitName);
      }
    Result.Blocks.push_back(BB);
  }
  return Result;
}

Expected<MeasurementByteLoop> byteLoop(Function &F, BasicBlock *Within) {
  return unitLoop(F, Within, Type::getInt8Ty(F.getContext()));
}

Expected<MeasurementByteLoop> copyLoop(Module &M,
                                       const TargetTransformInfo &TTI) {
  Function *F = createByteFunction(M, "measurement.copy");
  IRBuilder<> B(&F->getEntryBlock());
  auto *Copy = cast<MemCpyInst>(
      B.CreateMemCpy(F->getArg(LoopDestArg), Align(1), F->getArg(LoopSourceArg),
                     Align(1), F->getArg(LoopLengthArg)));
  B.CreateRetVoid();
  expandMemCpyAsLoop(Copy, TTI);
  Copy->eraseFromParent();
  return byteLoop(*F, nullptr);
}

Expected<std::pair<MeasurementByteLoop, MeasurementByteLoop>>
moveLoops(Module &M, const TargetTransformInfo &TTI) {
  Function *F = createByteFunction(M, "measurement.move");
  IRBuilder<> B(&F->getEntryBlock());
  Value *Dest = F->getArg(LoopDestArg);
  Value *Source = F->getArg(LoopSourceArg);
  auto *Move = cast<MemMoveInst>(B.CreateMemMove(
      Dest, Align(1), Source, Align(1), F->getArg(LoopLengthArg)));
  B.CreateRetVoid();
  if (!expandMemMoveAsLoop(Move, TTI))
    return createStringError("LowerMemIntrinsics does not expand memmove");
  Move->eraseFromParent();
  using namespace PatternMatch;
  for (BasicBlock &BB : *F) {
    BasicBlock *Backward, *Forward;
    if (!match(BB.getTerminator(),
               m_Br(m_SpecificICmp(ICmpInst::ICMP_ULT, m_Specific(Source),
                                   m_Specific(Dest)),
                    Backward, Forward)))
      continue;
    Expected<MeasurementByteLoop> ForwardLoop = byteLoop(*F, Forward);
    if (!ForwardLoop)
      return ForwardLoop.takeError();
    Expected<MeasurementByteLoop> BackwardLoop = byteLoop(*F, Backward);
    if (!BackwardLoop)
      return BackwardLoop.takeError();
    return std::pair(std::move(*ForwardLoop), std::move(*BackwardLoop));
  }
  return createStringError(
      "the memmove expansion has no source-before-destination branch");
}

Expected<MeasurementByteLoop> setLoop(Module &M,
                                      const TargetTransformInfo &TTI) {
  Function *F = createByteFunction(M, "measurement.set");
  IRBuilder<> B(&F->getEntryBlock());
  auto *Set = cast<MemSetInst>(
      B.CreateMemSet(F->getArg(LoopDestArg), B.getInt8(0),
                     F->getArg(LoopLengthArg), Align(1)));
  B.CreateRetVoid();
  expandMemSetAsLoop(Set, TTI);
  Set->eraseFromParent();
  return byteLoop(*F, nullptr);
}

Expected<MeasurementByteLoop>
patternLoop(Module &M, const TargetTransformInfo &TTI, Type *Pattern) {
  LLVMContext &Ctx = M.getContext();
  Type *Ptr = PointerType::getUnqual(Ctx);
  Type *Length = M.getDataLayout().getIntPtrType(Ctx);
  auto *F = Function::Create(
      FunctionType::get(Type::getVoidTy(Ctx), {Ptr, Pattern, Length}, false),
      GlobalValue::InternalLinkage, "measurement.set_pattern", M);
  IRBuilder<> B(BasicBlock::Create(Ctx, "entry", F));
  auto *Set = cast<MemSetPatternInst>(B.CreateIntrinsic(
      Intrinsic::experimental_memset_pattern, {Ptr, Pattern, Length},
      {F->getArg(PatternDestArg), F->getArg(PatternValueArg),
       F->getArg(PatternLengthArg), B.getFalse()}));
  B.CreateRetVoid();
  expandMemSetPatternAsLoop(Set, TTI);
  Set->eraseFromParent();
  return unitLoop(*F, nullptr, Pattern);
}

Expected<MeasurementByteLoop> compareLoop(Module &M) {
  Function *F = createByteFunction(M, "measurement.compare");
  LLVMContext &Ctx = M.getContext();
  Value *Length = F->getArg(LoopLengthArg);
  Type *Index = Length->getType();
  BasicBlock *Entry = &F->getEntryBlock();
  BasicBlock *Body = BasicBlock::Create(Ctx, "compare", F);
  BasicBlock *Exit = BasicBlock::Create(Ctx, "exit", F);
  IRBuilder<> B(Entry);
  Value *Zero = ConstantInt::get(Index, 0);
  B.CreateCondBr(B.CreateICmpNE(Length, Zero), Body, Exit);
  B.SetInsertPoint(Body);
  PHINode *At = B.CreatePHI(Index, 2, "index");
  PHINode *Differs = B.CreatePHI(B.getInt1Ty(), 2, "differs");
  Value *Left = B.CreateLoad(B.getInt8Ty(),
                             B.CreateInBoundsGEP(B.getInt8Ty(),
                                                 F->getArg(LoopDestArg), At));
  Value *Right = B.CreateLoad(
      B.getInt8Ty(),
      B.CreateInBoundsGEP(B.getInt8Ty(), F->getArg(LoopSourceArg), At));
  Value *NextDiffers = B.CreateOr(Differs, B.CreateICmpNE(Left, Right));
  Value *Next = B.CreateAdd(At, ConstantInt::get(Index, 1));
  B.CreateCondBr(B.CreateICmpULT(Next, Length), Body, Exit);
  At->addIncoming(Zero, Entry);
  At->addIncoming(Next, Body);
  Differs->addIncoming(B.getFalse(), Entry);
  Differs->addIncoming(NextDiffers, Body);
  B.SetInsertPoint(Exit);
  B.CreateRetVoid();
  return byteLoop(*F, nullptr);
}

} // namespace

Expected<MeasurementByteLoops>
llvm::buildMeasurementByteLoops(Module &M, ArrayRef<Type *> PatternTypes) {
  TargetTransformInfo TTI(M.getDataLayout());
  Expected<MeasurementByteLoop> Copy = copyLoop(M, TTI);
  if (!Copy)
    return Copy.takeError();
  auto Move = moveLoops(M, TTI);
  if (!Move)
    return Move.takeError();
  Expected<MeasurementByteLoop> Set = setLoop(M, TTI);
  if (!Set)
    return Set.takeError();
  SmallVector<std::pair<Type *, MeasurementByteLoop>, 0> SetPatterns;
  for (Type *Pattern : PatternTypes) {
    Expected<MeasurementByteLoop> Loop = patternLoop(M, TTI, Pattern);
    if (!Loop)
      return Loop.takeError();
    SetPatterns.push_back({Pattern, std::move(*Loop)});
  }
  Expected<MeasurementByteLoop> Compare = compareLoop(M);
  if (!Compare)
    return Compare.takeError();
  return MeasurementByteLoops{std::move(*Copy),        std::move(Move->first),
                              std::move(Move->second), std::move(*Set),
                              std::move(SetPatterns),  std::move(*Compare)};
}

PreservedAnalyses MeasurementPlacementPass::run(Function &F,
                                                FunctionAnalysisManager &AM) {
  unsigned Kind = F.getContext().getMDKindID(BlockCostKind);
  unsigned ByteKind = F.getContext().getMDKindID(ByteCostKind);
  auto &TLI = AM.getResult<TargetLibraryAnalysis>(F);
  MapVector<BasicBlock *, AccumulatorCosts> Costs;
  SmallVector<
      std::tuple<Instruction *, MeasurementByteCall, AccumulatorCostTuples>>
      ByteCosts;
  for (BasicBlock &BB : F) {
    if (std::optional<AccumulatorCosts> BlockCosts = readBlockCosts(BB))
      Costs.insert({&BB, std::move(*BlockCosts)});
    for (Instruction &I : BB) {
      const MDNode *Node = I.getMetadata(ByteKind);
      if (!Node)
        continue;
      auto *CB = dyn_cast<CallBase>(&I);
      std::optional<MeasurementByteCall> Call =
          CB ? getMeasurementByteCall(*CB, TLI) : std::nullopt;
      if (!Call) {
        F.getContext().emitError(&I, Twine("!") + ByteCostKind +
                                         " is only valid on memcpy, memmove, "
                                         "memset, memset.pattern, memcmp and "
                                         "bcmp calls");
        continue;
      }
      std::optional<AccumulatorCostTuples> PerByte =
          Call->Kind == MeasurementByteCall::Move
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
  auto &ORE = AM.getResult<OptimizationRemarkEmitterAnalysis>(F);
  for (auto &[Call, Info, PerByte] : ByteCosts) {
    auto IsZero = [](uint64_t Cost) { return !Cost; };
    if (all_of(PerByte,
               [&](const auto &Entry) { return all_of(Entry.second, IsZero); }))
      continue;
    IRBuilder<> B(Call);
    Value *Bytes = B.CreateZExtOrTrunc(Info.Length, B.getInt64Ty());
    Value *Backward =
        Info.Kind == MeasurementByteCall::Move
            ? createMemMoveCopiesBackward(B, Info.Source, Info.Dest, TTI)
            : nullptr;
    for (auto &[Accumulator, Values] : PerByte) {
      if (all_of(Values, IsZero))
        continue;
      Value *Cost = B.getInt64(Values[ForwardCost]);
      std::string K = "bytes*" + utostr(Values[ForwardCost]);
      if (Backward) {
        Cost = B.CreateSelect(Backward, B.getInt64(Values[BackwardCost]), Cost);
        K = "bytes*(backward ? " + utostr(Values[BackwardCost]) + " : " +
            utostr(Values[ForwardCost]) + ")";
      }
      addToAccumulator(Call, Accumulator, B.CreateMul(Bytes, Cost));
      if (ORE.enabled()) {
        Origins Covered;
        addOrigins(*Call, Covered);
        remarkAdd(ORE, Call->getDebugLoc(), Call->getParent(), Accumulator,
                  "libc", K, Covered);
      }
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
    MapVector<GlobalVariable *, Origins> Covered;
    for (BasicBlock *BB : L->blocks()) {
      Hoisted.insert(BB);
      auto It = Costs.find(BB);
      if (It != Costs.end())
        for (auto [Accumulator, Cost] : It->second) {
          Body[Accumulator] += Cost;
          if (Cost && ORE.enabled())
            addOrigins(*BB, Covered[Accumulator]);
        }
    }
    Type *I64 = Type::getInt64Ty(F.getContext());
    for (auto [Accumulator, Cost] : Body)
      if (Cost)
        LoopAdds.push_back({L, Accumulator, Trips, Cost,
                            SE.getMulExpr(Trips, SE.getConstant(I64, Cost)),
                            std::move(Covered[Accumulator])});
  }

  SmallVector<std::pair<LoopAdd, Value *>> Amounts;
  for (const LoopAdd &Add : LoopAdds)
    Amounts.push_back({Add, Expander.expandCodeFor(
                                Add.Amount, Add.Amount->getType(),
                                Add.L->getLoopPreheader()->getTerminator())});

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
    Origins Covered;
    if (ORE.enabled())
      addOrigins(*BB, Covered);
    DebugLoc Loc = firstLoc(*BB);
    for (auto [Accumulator, Cost] : BlockCosts)
      if (Cost) {
        addToAccumulator(&*InsertPt, Accumulator,
                         ConstantInt::get(Type::getInt64Ty(F.getContext()),
                                          Cost));
        remarkAdd(ORE, Loc, BB, Accumulator, "block", utostr(Cost), Covered);
      }
  }
  for (auto &[Add, Amount] : Amounts) {
    BasicBlock *Preheader = Add.L->getLoopPreheader();
    addToAccumulator(Preheader->getTerminator(), Add.Accumulator, Amount);
    if (!ORE.enabled())
      continue;
    std::string K;
    raw_string_ostream OS(K);
    Add.Trips->print(OS);
    OS << '*' << Add.Cost;
    remarkAdd(ORE, Add.L->getStartLoc(), Preheader, Add.Accumulator, "loop", K,
              Add.Covered);
  }

  PreservedAnalyses PA;
  PA.preserveSet<CFGAnalyses>();
  return PA;
}
