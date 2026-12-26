//===- MeasurementGraph.cpp - Priced block graphs of measured functions ---===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "llvm/Analysis/MeasurementGraph.h"
#include "llvm/ADT/DenseMap.h"
#include "llvm/ADT/MapVector.h"
#include "llvm/ADT/STLExtras.h"
#include "llvm/Analysis/LoopInfo.h"
#include "llvm/IR/Constants.h"
#include "llvm/IR/Dominators.h"
#include "llvm/IR/Function.h"
#include "llvm/IR/GlobalAlias.h"
#include "llvm/IR/InstrTypes.h"
#include "llvm/IR/Instructions.h"
#include "llvm/IR/IntrinsicInst.h"
#include "llvm/IR/MeasurementMetadata.h"
#include "llvm/IR/Metadata.h"
#include "llvm/IR/Module.h"
#include "llvm/IR/ModuleSummaryIndex.h"
#include <map>

using namespace llvm;

namespace {

constexpr StringLiteral BlockCostKind = "measurement.block_cost";
constexpr StringLiteral ClassCostKind = "measurement.class_cost";
constexpr StringLiteral NamedRegionsName = "llvm.measurement.min_iteration";
constexpr StringLiteral LoopOptionName = "llvm.loop.measurement";
constexpr uint64_t EncodingVersion = 1;
constexpr unsigned IdBits = 128;
constexpr unsigned WordBits = 64;

enum NamedRegionOperand : unsigned { NamedAccumulator, NamedRegion };
enum RecordOperand : unsigned { RecordRegion = 1, RecordContext, RecordPoints };
enum AxisOperand : unsigned { AxisRegion, AxisIndex };
enum LoopOption : unsigned { OptionName, OptionRegion, OptionOrdinal };
enum CostOperand : unsigned { CostAccumulator, CostValue, CostWidth };
enum ClassCostOperand : unsigned {
  ClassCostClass,
  ClassCostAccumulator,
  ClassCostValue,
  ClassCostWidth
};
enum ExpressionOperand : unsigned { ExpressionOp, ExpressionLeft, ExpressionRight };

Error graphError(const Function &F, const Twine &Message) {
  return createStringError("measurement graph of " + F.getName() + ": " +
                           Message);
}

MeasurementRegionId regionId(const APInt &Id) {
  return {Id.extractBitsAsZExtValue(WordBits, WordBits),
          Id.extractBitsAsZExtValue(WordBits, 0)};
}

std::optional<MeasurementRegionId> idOf(const Metadata *MD) {
  auto *Id = mdconst::dyn_extract_or_null<ConstantInt>(MD);
  if (!Id || Id->getBitWidth() != IdBits)
    return std::nullopt;
  return regionId(Id->getValue());
}

SmallVector<MeasurementRegionId, 1> namedRegions(const Module &M) {
  SmallVector<MeasurementRegionId, 1> Ids;
  if (const NamedMDNode *Named = M.getNamedMetadata(NamedRegionsName))
    for (const MDNode *Entry : Named->operands())
      if (Entry->getNumOperands() > NamedRegion)
        if (std::optional<MeasurementRegionId> Id =
                idOf(Entry->getOperand(NamedRegion));
            Id && !is_contained(Ids, *Id))
          Ids.push_back(*Id);
  return Ids;
}

struct Affine {
  std::map<uint32_t, uint64_t> Terms;
  uint64_t Constant = 0;
};

using Element = std::pair<uint32_t, uint64_t>;

struct RegionScan {
  MeasurementRegionId Id;
  MeasurementGraph::Region Region;
  DenseMap<const Metadata *, const Loop *> Bound;
  DenseMap<const Loop *, uint32_t> LoopUnits;
  std::optional<uint32_t> StraightUnit;
  DenseMap<const Metadata *, uint32_t> Leaves;
  DenseMap<const Metadata *, uint32_t> Contexts;
  std::map<std::pair<uint32_t, std::vector<std::pair<uint32_t, uint64_t>>>,
           uint32_t>
      Keys;
  std::map<std::tuple<uint32_t, uint32_t, uint64_t>, uint32_t> Iterations;
  DenseMap<const Instruction *, SmallVector<SmallVector<uint32_t, 1>, 1>>
      Identity;
};

class Builder {
  const Function &F;
  DominatorTree DT;
  LoopInfo LI;
  DenseMap<const BasicBlock *, uint32_t> BlockIndex;
  SmallVector<RegionScan, 1> Scans;

public:
  explicit Builder(const Function &F)
      : F(F), DT(const_cast<Function &>(F)), LI(DT) {
    for (const BasicBlock &BB : F)
      BlockIndex.try_emplace(&BB, BlockIndex.size());
    for (MeasurementRegionId Id : namedRegions(*F.getParent())) {
      RegionScan S;
      S.Id = Id;
      S.Region.Id = Id;
      Scans.push_back(std::move(S));
    }
  }

  Error scan() {
    for (RegionScan &S : Scans) {
      bindLoops(S);
      for (const BasicBlock &BB : F)
        for (const Instruction &I : BB)
          if (Error E = identify(S, I))
            return E;
    }
    return Error::success();
  }

  using ClassKeys = SmallVector<SmallVector<SmallVector<uint32_t, 1>, 1>, 1>;

  Expected<SmallVector<uint32_t, 4>> classesOf(const BasicBlock &BB,
                                               ClassKeys &Keys) {
    SmallVector<uint32_t, 4> Classes;
    for (const Instruction &I : BB) {
      SmallVector<SmallVector<uint32_t, 1>, 1> Key;
      for (RegionScan &S : Scans) {
        Expected<SmallVector<uint32_t, 1>> Share = shareOf(S, I);
        if (!Share)
          return Share.takeError();
        Key.push_back(std::move(*Share));
      }
      auto It = find(Keys, Key);
      Classes.push_back(It - Keys.begin());
      if (It == Keys.end())
        Keys.push_back(std::move(Key));
    }
    return Classes;
  }

  Expected<MeasurementCostClasses> costClasses() {
    MeasurementCostClasses Result;
    for (const BasicBlock &BB : F) {
      ClassKeys Keys;
      Expected<SmallVector<uint32_t, 4>> Classes = classesOf(BB, Keys);
      if (!Classes)
        return Classes.takeError();
      SmallVector<SmallVector<const Instruction *, 4>, 1> Lists(Keys.size());
      for (auto [I, Class] : zip_equal(BB, *Classes))
        Lists[Class].push_back(&I);
      Result.push_back({&BB, std::move(Lists)});
    }
    return Result;
  }

  Expected<MeasurementGraph> graph() {
    MeasurementGraph G;
    for (const BasicBlock &BB : F) {
      MeasurementGraph::Block Block;
      const Instruction *Term = BB.getTerminator();
      for (const BasicBlock *Succ : successors(&BB))
        Block.Successors.push_back(BlockIndex.lookup(Succ));
      Block.Returns = isa<ReturnInst>(Term);
      ClassKeys Keys;
      Expected<SmallVector<uint32_t, 4>> Classes = classesOf(BB, Keys);
      if (!Classes)
        return Classes.takeError();
      Expected<SmallVector<SmallVector<uint64_t, 1>, 1>> Costs =
          classCosts(BB, Keys.size(), G.Accumulators);
      if (!Costs)
        return Costs.takeError();
      for (auto [Key, Cost] : zip_equal(Keys, *Costs))
        Block.Classes.push_back({std::move(Cost), {}, std::move(Key)});
      for (auto [I, Class] : zip_equal(BB, *Classes))
        if (std::optional<MeasurementGraph::Call> Call = callOf(I))
          Block.Classes[Class].Calls.push_back(*Call);
      for (RegionScan &S : Scans) {
        SmallVector<uint32_t, 1> Present;
        for (const Instruction &I : BB)
          for (const auto &Group : S.Identity.lookup(&I))
            for (uint32_t Id : Group)
              if (!is_contained(Present, Id))
                Present.push_back(Id);
        Block.Present.push_back(std::move(Present));
      }
      G.Blocks.push_back(std::move(Block));
    }
    for (MeasurementGraph::Block &Block : G.Blocks)
      for (MeasurementGraph::Class &Class : Block.Classes)
        Class.Costs.resize(G.Accumulators.size());
    for (RegionScan &S : Scans)
      G.Regions.push_back(std::move(S.Region));
    return G;
  }

private:
  void bindLoops(RegionScan &S) {
    for (const Loop *L : LI.getLoopsInPreorder()) {
      MDNode *LoopID = L->getLoopID();
      if (!LoopID)
        continue;
      for (const MDOperand &Op : LoopID->operands()) {
        auto *Option = dyn_cast_if_present<MDTuple>(Op.get());
        if (!Option || Option->getNumOperands() != OptionOrdinal + 1 ||
            !Option->getOperand(OptionName).equalsStr(LoopOptionName))
          continue;
        if (idOf(Option->getOperand(OptionRegion)) == S.Id)
          S.Bound.try_emplace(Option->getOperand(OptionOrdinal), L);
      }
    }
  }

  uint32_t leaf(RegionScan &S, const Metadata *MD) {
    return S.Leaves.try_emplace(MD, S.Leaves.size()).first->second;
  }

  using Values = SmallVector<Affine, 1>;

  Expected<uint64_t> constant(RegionScan &S, const MDTuple *Expr) {
    Expected<Values> V = values(S, Expr);
    if (!V)
      return V.takeError();
    if (V->size() != 1 || !V->front().Terms.empty())
      return graphError(F, "a lane count is not a constant");
    return V->front().Constant;
  }

  Expected<Values> values(RegionScan &S, const MDTuple *Expr) {
    using namespace measurement;
    auto *Code = mdconst::dyn_extract<ConstantInt>(Expr->getOperand(ExpressionOp));
    switch (static_cast<Op>(Code->getZExtValue())) {
    case Op::Ordinal:
    case Op::Offset: {
      Affine A;
      A.Terms[leaf(S, Expr)] = 1;
      return Values{A};
    }
    case Op::Natural: {
      Affine A;
      A.Constant = mdconst::extract<ConstantInt>(Expr->getOperand(ExpressionLeft))
                       ->getZExtValue();
      return Values{A};
    }
    case Op::VScale: {
      Attribute Range = F.getFnAttribute(Attribute::VScaleRange);
      std::optional<unsigned> Max =
          Range.isValid() ? Range.getVScaleRangeMax() : std::nullopt;
      if (!Max || *Max != Range.getVScaleRangeMin())
        return graphError(F, "the vector width depends on vscale, which the "
                             "function's vscale_range does not pin");
      Affine A;
      A.Constant = *Max;
      return Values{A};
    }
    case Op::Lanes: {
      Expected<uint64_t> Count =
          constant(S, cast<MDTuple>(Expr->getOperand(ExpressionLeft)));
      if (!Count)
        return Count.takeError();
      Values Lanes;
      for (uint64_t Lane = 0; Lane != *Count; ++Lane) {
        Affine A;
        A.Constant = Lane;
        Lanes.push_back(A);
      }
      return Lanes;
    }
    case Op::Add:
    case Op::Multiply: {
      Expected<Values> L =
          values(S, cast<MDTuple>(Expr->getOperand(ExpressionLeft)));
      if (!L)
        return L.takeError();
      Expected<Values> R =
          values(S, cast<MDTuple>(Expr->getOperand(ExpressionRight)));
      if (!R)
        return R.takeError();
      bool IsAdd = static_cast<Op>(Code->getZExtValue()) == Op::Add;
      Values Result;
      for (const Affine &A : *L)
        for (const Affine &B : *R) {
          if (IsAdd) {
            Affine Sum = A;
            for (auto [Leaf, Coefficient] : B.Terms)
              Sum.Terms[Leaf] += Coefficient;
            Sum.Constant += B.Constant;
            Result.push_back(std::move(Sum));
            continue;
          }
          if (!A.Terms.empty() && !B.Terms.empty())
            return graphError(F, "an iteration index multiplies two ordinals");
          Affine Scaled = A.Terms.empty() ? B : A;
          uint64_t Factor = A.Terms.empty() ? A.Constant : B.Constant;
          for (auto &Term : Scaled.Terms)
            Term.second *= Factor;
          Scaled.Constant *= Factor;
          Result.push_back(std::move(Scaled));
        }
      return Result;
    }
    }
    return graphError(F, "unknown iteration index opcode");
  }

  uint32_t unitOf(RegionScan &S, const Affine &A, const BasicBlock *BB) {
    for (auto [Leaf, Coefficient] : A.Terms)
      for (auto [Ordinal, L] : S.Bound)
        if (S.Leaves.lookup(Ordinal) == Leaf && S.Leaves.contains(Ordinal) &&
            L->contains(BB))
          return loopUnit(S, L);
    return straightUnit(S);
  }

  uint32_t loopUnit(RegionScan &S, const Loop *L) {
    auto [It, Inserted] = S.LoopUnits.try_emplace(L, S.Region.Units.size());
    if (Inserted) {
      MeasurementGraph::Unit U{true, BlockIndex.lookup(L->getHeader()), {}};
      for (const BasicBlock *BB : L->blocks())
        U.Blocks.push_back(BlockIndex.lookup(BB));
      sort(U.Blocks);
      S.Region.Units.push_back(std::move(U));
    }
    return It->second;
  }

  uint32_t straightUnit(RegionScan &S) {
    if (!S.StraightUnit) {
      S.StraightUnit = S.Region.Units.size();
      MeasurementGraph::Unit U{false, 0, {}};
      for (uint32_t Index = 0; Index != BlockIndex.size(); ++Index)
        U.Blocks.push_back(Index);
      S.Region.Units.push_back(std::move(U));
    }
    return *S.StraightUnit;
  }

  uint32_t iteration(RegionScan &S, uint32_t Unit, const Metadata *Context,
                     const Affine &A) {
    uint32_t ContextId =
        S.Contexts.try_emplace(Context, S.Contexts.size()).first->second;
    std::vector<std::pair<uint32_t, uint64_t>> Terms;
    for (auto [Leaf, Coefficient] : A.Terms)
      if (Coefficient)
        Terms.push_back({Leaf, Coefficient});
    auto [KeyIt, NewKey] =
        S.Keys.try_emplace({ContextId, Terms}, S.Region.Keys.size());
    if (NewKey)
      S.Region.Keys.push_back(
          {ContextId, SmallVector<std::pair<uint32_t, uint64_t>, 1>(Terms.begin(),
                                                                   Terms.end())});
    auto [It, Inserted] = S.Iterations.try_emplace(
        {Unit, KeyIt->second, A.Constant}, S.Region.Iterations.size());
    if (Inserted)
      S.Region.Iterations.push_back({Unit, KeyIt->second, A.Constant});
    return It->second;
  }

  Error identify(RegionScan &S, const Instruction &I) {
    const MDNode *Records = I.getMetadata(LLVMContext::MD_measurement);
    if (!Records)
      return Error::success();
    SmallVector<SmallVector<uint32_t, 1>, 1> Groups;
    for (const MDOperand &Op : Records->operands()) {
      const auto *Record = cast<MDTuple>(Op.get());
      if (idOf(Record->getOperand(RecordRegion)) != S.Id)
        continue;
      const Metadata *Context = Record->getOperand(RecordContext);
      for (const MDOperand &Point :
           cast<MDTuple>(Record->getOperand(RecordPoints))->operands())
        for (const MDOperand &AxisOp : cast<MDTuple>(Point.get())->operands()) {
          const auto *Axis = cast<MDTuple>(AxisOp.get());
          if (idOf(Axis->getOperand(AxisRegion)) != S.Id)
            continue;
          Expected<Values> V =
              values(S, cast<MDTuple>(Axis->getOperand(AxisIndex)));
          if (!V)
            return V.takeError();
          uint32_t Unit = unitOf(S, V->front(), I.getParent());
          SmallVector<uint32_t, 1> Group;
          for (const Affine &A : *V) {
            uint32_t Id = iteration(S, Unit, Context, A);
            if (!is_contained(Group, Id))
              Group.push_back(Id);
          }
          sortByIndex(S, Group);
          if (!is_contained(Groups, Group))
            Groups.push_back(std::move(Group));
        }
    }
    if (!Groups.empty())
      S.Identity[&I] = std::move(Groups);
    return Error::success();
  }

  static void sortByIndex(const RegionScan &S, SmallVectorImpl<uint32_t> &Ids) {
    stable_sort(Ids, [&](uint32_t A, uint32_t B) {
      const auto &IA = S.Region.Iterations[A];
      const auto &IB = S.Region.Iterations[B];
      return std::tie(IA.Constant, IA.Key) < std::tie(IB.Constant, IB.Key);
    });
  }

  std::optional<uint32_t> enclosingUnit(RegionScan &S, const BasicBlock *BB) {
    for (const Loop *L = LI.getLoopFor(BB); L; L = L->getParentLoop())
      if (auto It = S.LoopUnits.find(L); It != S.LoopUnits.end())
        return It->second;
    return std::nullopt;
  }

  SmallVector<uint32_t, 1> unitIterations(const RegionScan &S, uint32_t Unit) {
    SmallVector<uint32_t, 1> Ids;
    for (auto [Id, It] : enumerate(S.Region.Iterations))
      if (It.Unit == Unit)
        Ids.push_back(Id);
    sortByIndex(S, Ids);
    return Ids;
  }

  Expected<SmallVector<uint32_t, 1>> shareOf(RegionScan &S,
                                             const Instruction &I) {
    auto It = S.Identity.find(&I);
    if (It == S.Identity.end()) {
      if (std::optional<uint32_t> Unit = enclosingUnit(S, I.getParent()))
        return unitIterations(S, *Unit);
      return SmallVector<uint32_t, 1>();
    }
    const auto &Groups = It->second;
    for (const auto &Candidate : Groups)
      if (all_of(Groups, [&](const auto &Other) {
            return &Other == &Candidate ||
                   MeasurementGraph::isLater(S.Region, Other.front(),
                                             Candidate.front());
          }))
        return Candidate;
    return graphError(F, "an instruction carries iterations of one region "
                         "that have no earliest one");
  }

  Expected<SmallVector<SmallVector<uint64_t, 1>, 1>>
  classCosts(const BasicBlock &BB, size_t NumClasses,
             SmallVectorImpl<uint64_t> &Accumulators) {
    const Instruction *Term = BB.getTerminator();
    auto AccumulatorIndex = [&](const Metadata *MD) -> std::optional<size_t> {
      auto *GV = mdconst::dyn_extract_or_null<GlobalValue>(MD);
      if (!GV)
        return std::nullopt;
      uint64_t GUID = GlobalValue::getGUIDAssumingExternalLinkage(GV->getName());
      auto It = find(Accumulators, GUID);
      if (It != Accumulators.end())
        return It - Accumulators.begin();
      Accumulators.push_back(GUID);
      return Accumulators.size() - 1;
    };
    SmallVector<SmallVector<uint64_t, 1>, 1> Costs(NumClasses);
    auto Set = [](SmallVector<uint64_t, 1> &Row, size_t Index, uint64_t Cost) {
      if (Row.size() <= Index)
        Row.resize(Index + 1);
      Row[Index] = Cost;
    };
    const MDNode *Block = Term->getMetadata(BlockCostKind);
    const MDNode *Classes = Term->getMetadata(ClassCostKind);
    if (NumClasses == 1 && Classes)
      return graphError(F, "a block with one cost class has !" + ClassCostKind);
    if (NumClasses > 1 && Block && !Classes)
      return graphError(F, "a block with " + Twine(NumClasses) +
                               " cost classes has no !" + ClassCostKind);
    if (Block) {
      if (Block->getNumOperands() % CostWidth)
        return graphError(F, "malformed !" + BlockCostKind);
      for (unsigned Op = 0; Op != Block->getNumOperands(); Op += CostWidth) {
        std::optional<size_t> Index =
            AccumulatorIndex(Block->getOperand(Op + CostAccumulator));
        auto *Cost = mdconst::dyn_extract_or_null<ConstantInt>(
            Block->getOperand(Op + CostValue));
        if (!Index || !Cost)
          return graphError(F, "malformed !" + BlockCostKind);
        if (NumClasses == 1)
          Set(Costs.front(), *Index, Cost->getZExtValue());
      }
    }
    if (Classes) {
      if (Classes->getNumOperands() % ClassCostWidth)
        return graphError(F, "malformed !" + ClassCostKind);
      SmallVector<SmallVector<bool, 1>, 1> Seen(NumClasses);
      for (unsigned Op = 0; Op != Classes->getNumOperands();
           Op += ClassCostWidth) {
        auto *Class = mdconst::dyn_extract_or_null<ConstantInt>(
            Classes->getOperand(Op + ClassCostClass));
        std::optional<size_t> Index =
            AccumulatorIndex(Classes->getOperand(Op + ClassCostAccumulator));
        auto *Cost = mdconst::dyn_extract_or_null<ConstantInt>(
            Classes->getOperand(Op + ClassCostValue));
        if (!Class || !Index || !Cost || Class->getZExtValue() == 0 ||
            Class->getZExtValue() > NumClasses)
          return graphError(F, "malformed !" + ClassCostKind);
        Set(Costs[Class->getZExtValue() - 1], *Index, Cost->getZExtValue());
        auto &Row = Seen[Class->getZExtValue() - 1];
        if (Row.size() <= *Index)
          Row.resize(*Index + 1);
        Row[*Index] = true;
      }
      if (Block)
        for (unsigned Op = 0; Op != Block->getNumOperands(); Op += CostWidth) {
          size_t Index = *AccumulatorIndex(Block->getOperand(Op + CostAccumulator));
          for (auto &Row : Seen)
            if (Row.size() <= Index || !Row[Index])
              return graphError(F, "!" + ClassCostKind +
                                       " does not price every class for "
                                       "every accumulator of the block");
        }
    }
    return Costs;
  }

  std::optional<MeasurementGraph::Call> callOf(const Instruction &I) {
    const auto *CB = dyn_cast<CallBase>(&I);
    if (!CB || isa<IntrinsicInst>(CB) || CB->isInlineAsm())
      return std::nullopt;
    const Value *Callee = CB->getCalledOperand()->stripPointerCasts();
    if (const auto *GA = dyn_cast<GlobalAlias>(Callee))
      Callee = GA->getAliaseeObject();
    if (const auto *Fn = dyn_cast_if_present<Function>(Callee))
      return MeasurementGraph::Call{MeasurementGraph::CallKind::Direct,
                                    Fn->getGUID()};
    return MeasurementGraph::Call{
        MeasurementGraph::CallKind::Indirect,
        FunctionSummary::signatureTypeId(CB->getFunctionType())};
  }
};

class Writer {
  std::vector<uint64_t> &Words;

public:
  explicit Writer(std::vector<uint64_t> &Words) : Words(Words) {}
  void word(uint64_t W) { Words.push_back(W); }
  template <typename T> void list(ArrayRef<T> Items) {
    word(Items.size());
    for (const T &Item : Items)
      word(static_cast<uint64_t>(Item));
  }
};

class Reader {
  ArrayRef<uint64_t> Words;
  bool Failed = false;

public:
  explicit Reader(ArrayRef<uint64_t> Words) : Words(Words) {}
  uint64_t word() {
    if (Words.empty()) {
      Failed = true;
      return 0;
    }
    uint64_t W = Words.front();
    Words = Words.drop_front();
    return W;
  }
  uint64_t count() {
    uint64_t N = word();
    if (N > Words.size()) {
      Failed = true;
      return 0;
    }
    return N;
  }
  template <typename T, unsigned N> void list(SmallVector<T, N> &Items) {
    uint64_t Count = count();
    for (uint64_t Index = 0; Index != Count; ++Index)
      Items.push_back(static_cast<T>(word()));
  }
  bool failed() const { return Failed || !Words.empty(); }
};

} // namespace

bool MeasurementGraph::isLater(const Region &R, uint32_t Later,
                               uint32_t Earlier) {
  const Iteration &L = R.Iterations[Later];
  const Iteration &E = R.Iterations[Earlier];
  const Key &LK = R.Keys[L.Key];
  const Key &EK = R.Keys[E.Key];
  if (LK.Context != EK.Context || L.Constant <= E.Constant)
    return false;
  for (auto [Leaf, Coefficient] : EK.Terms) {
    auto It = find_if(LK.Terms, [&](const auto &T) { return T.first == Leaf; });
    if (It == LK.Terms.end() || It->second < Coefficient)
      return false;
  }
  return true;
}

std::vector<uint64_t> MeasurementGraph::encode() const {
  std::vector<uint64_t> Words;
  Writer W(Words);
  W.word(EncodingVersion);
  W.list(ArrayRef(Accumulators));
  W.word(Regions.size());
  for (const Region &R : Regions) {
    W.word(R.Id.High);
    W.word(R.Id.Low);
    W.word(R.Units.size());
    for (const Unit &U : R.Units) {
      W.word(U.Loop);
      W.word(U.Header);
      W.list(ArrayRef(U.Blocks));
    }
    W.word(R.Keys.size());
    for (const Key &K : R.Keys) {
      W.word(K.Context);
      W.word(K.Terms.size());
      for (auto [Leaf, Coefficient] : K.Terms) {
        W.word(Leaf);
        W.word(Coefficient);
      }
    }
    W.word(R.Iterations.size());
    for (const Iteration &It : R.Iterations) {
      W.word(It.Unit);
      W.word(It.Key);
      W.word(It.Constant);
    }
  }
  W.word(Blocks.size());
  for (const Block &B : Blocks) {
    W.word(B.Returns);
    W.list(ArrayRef(B.Successors));
    for (const auto &Present : B.Present)
      W.list(ArrayRef(Present));
    W.word(B.Classes.size());
    for (const Class &C : B.Classes) {
      for (uint64_t Cost : C.Costs)
        W.word(Cost);
      W.word(C.Calls.size());
      for (const Call &Call : C.Calls) {
        W.word(static_cast<uint64_t>(Call.Kind));
        W.word(Call.Target);
      }
      for (const auto &Share : C.Shares)
        W.list(ArrayRef(Share));
    }
  }
  return Words;
}

Expected<MeasurementGraph> MeasurementGraph::decode(ArrayRef<uint64_t> Words) {
  Reader R(Words);
  MeasurementGraph G;
  if (R.word() != EncodingVersion)
    return createStringError("unknown measurement graph encoding version");
  R.list(G.Accumulators);
  uint64_t NumRegions = R.count();
  for (uint64_t RI = 0; RI != NumRegions; ++RI) {
    Region Reg;
    Reg.Id.High = R.word();
    Reg.Id.Low = R.word();
    uint64_t NumUnits = R.count();
    for (uint64_t UI = 0; UI != NumUnits; ++UI) {
      Unit U;
      U.Loop = R.word();
      U.Header = R.word();
      R.list(U.Blocks);
      Reg.Units.push_back(std::move(U));
    }
    uint64_t NumKeys = R.count();
    for (uint64_t KI = 0; KI != NumKeys; ++KI) {
      Key K;
      K.Context = R.word();
      uint64_t NumTerms = R.count();
      for (uint64_t TI = 0; TI != NumTerms; ++TI) {
        uint32_t Leaf = R.word();
        K.Terms.push_back({Leaf, R.word()});
      }
      Reg.Keys.push_back(std::move(K));
    }
    uint64_t NumIterations = R.count();
    for (uint64_t II = 0; II != NumIterations; ++II) {
      Iteration It;
      It.Unit = R.word();
      It.Key = R.word();
      It.Constant = R.word();
      Reg.Iterations.push_back(It);
    }
    G.Regions.push_back(std::move(Reg));
  }
  uint64_t NumBlocks = R.count();
  for (uint64_t BI = 0; BI != NumBlocks; ++BI) {
    Block B;
    B.Returns = R.word();
    R.list(B.Successors);
    for (uint64_t RI = 0; RI != NumRegions; ++RI)
      R.list(B.Present.emplace_back());
    uint64_t NumClasses = R.count();
    for (uint64_t CI = 0; CI != NumClasses; ++CI) {
      Class C;
      for (size_t AI = 0; AI != G.Accumulators.size(); ++AI)
        C.Costs.push_back(R.word());
      uint64_t NumCalls = R.count();
      for (uint64_t CallI = 0; CallI != NumCalls; ++CallI) {
        auto Kind = static_cast<CallKind>(R.word());
        C.Calls.push_back({Kind, R.word()});
      }
      for (uint64_t RI = 0; RI != NumRegions; ++RI)
        R.list(C.Shares.emplace_back());
      B.Classes.push_back(std::move(C));
    }
    G.Blocks.push_back(std::move(B));
  }
  if (R.failed())
    return createStringError("malformed measurement graph");
  for (const Block &B : G.Blocks)
    for (uint32_t Succ : B.Successors)
      if (Succ >= G.Blocks.size())
        return createStringError("malformed measurement graph");
  return G;
}

Expected<MeasurementCostClasses>
llvm::computeMeasurementCostClasses(const Function &F) {
  Builder B(F);
  if (Error E = B.scan())
    return std::move(E);
  return B.costClasses();
}

Expected<std::optional<MeasurementGraph>>
llvm::buildMeasurementGraph(const Function &F) {
  bool Priced = any_of(F, [](const BasicBlock &BB) {
    return BB.getTerminator() &&
           BB.getTerminator()->getMetadata(BlockCostKind);
  });
  if (!Priced)
    return std::nullopt;
  Builder B(F);
  if (Error E = B.scan())
    return std::move(E);
  Expected<MeasurementGraph> G = B.graph();
  if (!G)
    return G.takeError();
  return std::optional<MeasurementGraph>(std::move(*G));
}
