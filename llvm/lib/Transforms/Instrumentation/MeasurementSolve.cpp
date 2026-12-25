//===- MeasurementSolve.cpp - Least iteration costs of named regions ------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "llvm/Transforms/Instrumentation/MeasurementSolve.h"
#include "llvm/ADT/DenseMap.h"
#include "llvm/ADT/STLExtras.h"
#include "llvm/IR/ModuleSummaryIndex.h"
#include "llvm/Support/MathExtras.h"
#include "llvm/Transforms/Instrumentation/MeasurementReachability.h"
#include <limits>
#include <map>
#include <queue>

using namespace llvm;

namespace {

constexpr uint64_t Unreachable = std::numeric_limits<uint64_t>::max();

uint64_t add(uint64_t A, uint64_t B) { return SaturatingAdd(A, B); }

enum Progress : unsigned { BeforeIteration, InIteration, AfterLater, NumProgress };

struct SolvedFunction {
  GlobalValue::GUID GUID;
  MeasurementGraph Graph;
};

class Solver {
  const ModuleSummaryIndex &Index;
  MeasurementAddressTaken Taken;
  std::map<GlobalValue::GUID, SolvedFunction> Functions;

public:
  explicit Solver(const ModuleSummaryIndex &Index)
      : Index(Index), Taken(MeasurementAddressTaken::collect(Index)) {}

  std::string name(GlobalValue::GUID GUID) const {
    if (ValueInfo VI = Index.getValueInfo(GUID); VI && !VI.name().empty())
      return VI.name().str();
    return std::to_string(GUID);
  }

  GlobalValue::GUID resolve(GlobalValue::GUID GUID) const {
    if (ValueInfo VI = Index.getValueInfo(GUID))
      for (const auto &Summary : VI.getSummaryList())
        if (const auto *AS = dyn_cast<AliasSummary>(Summary.get()))
          return AS->getAliaseeGUID();
    return GUID;
  }

  bool defined(GlobalValue::GUID GUID) const {
    ValueInfo VI = Index.getValueInfo(resolve(GUID));
    return VI && any_of(VI.getSummaryList(), [](const auto &Summary) {
             return isa<FunctionSummary>(Summary.get());
           });
  }

  Error load(const DenseSet<GlobalValue::GUID> &Reached) {
    SmallVector<GlobalValue::GUID, 0> Sorted(Reached.begin(), Reached.end());
    sort(Sorted);
    for (GlobalValue::GUID GUID : Sorted) {
      if (Functions.count(GUID))
        continue;
      ValueInfo VI = Index.getValueInfo(GUID);
      if (!VI)
        continue;
      for (const auto &Summary : VI.getSummaryList()) {
        const auto *FS = dyn_cast<FunctionSummary>(Summary.get());
        if (!FS)
          continue;
        if (FS->measurementGraph().empty())
          return createStringError("reached function " + name(GUID) +
                                   " has no priced graph");
        Expected<MeasurementGraph> Graph =
            MeasurementGraph::decode(FS->measurementGraph());
        if (!Graph)
          return createStringError("measurement graph of " + name(GUID) +
                                   ": " + toString(Graph.takeError()));
        Functions.try_emplace(GUID, SolvedFunction{GUID, std::move(*Graph)});
      }
    }
    return Error::success();
  }

  SmallVector<GlobalValue::GUID, 0> targets(const MeasurementGraph::Call &C) const {
    if (C.Kind == MeasurementGraph::CallKind::Direct) {
      if (defined(C.Target))
        return {resolve(C.Target)};
      return {};
    }
    return Taken.targets(C.Target);
  }

  static std::optional<size_t> accumulatorIndex(const MeasurementGraph &G,
                                                GlobalValue::GUID A) {
    auto It = find(G.Accumulators, A);
    if (It == G.Accumulators.end())
      return std::nullopt;
    return It - G.Accumulators.begin();
  }

  uint64_t callCost(const MeasurementGraph::Call &C,
                    const DenseMap<GlobalValue::GUID, uint64_t> &Least) const {
    SmallVector<GlobalValue::GUID, 0> Ts = targets(C);
    if (Ts.empty())
      return 0;
    uint64_t Best = Unreachable;
    for (GlobalValue::GUID T : Ts)
      Best = std::min(Best, Least.lookup_or(T, Unreachable));
    return Best;
  }

  uint64_t classCost(const MeasurementGraph &G, std::optional<size_t> Acc,
                     const MeasurementGraph::Class &C,
                     const DenseMap<GlobalValue::GUID, uint64_t> &Least) const {
    uint64_t Cost = Acc ? C.Costs[*Acc] : 0;
    for (const MeasurementGraph::Call &Call : C.Calls)
      Cost = add(Cost, callCost(Call, Least));
    return Cost;
  }

  uint64_t leastReturn(const SolvedFunction &F, GlobalValue::GUID A,
                       const DenseMap<GlobalValue::GUID, uint64_t> &Least) const {
    const MeasurementGraph &G = F.Graph;
    if (G.Blocks.empty())
      return Unreachable;
    std::optional<size_t> Acc = accumulatorIndex(G, A);
    SmallVector<uint64_t, 0> Weight;
    for (const MeasurementGraph::Block &B : G.Blocks) {
      uint64_t W = 0;
      for (const MeasurementGraph::Class &C : B.Classes)
        W = add(W, classCost(G, Acc, C, Least));
      Weight.push_back(W);
    }
    SmallVector<uint64_t, 0> Dist(G.Blocks.size(), Unreachable);
    using Item = std::pair<uint64_t, uint32_t>;
    std::priority_queue<Item, std::vector<Item>, std::greater<Item>> Queue;
    Dist[0] = Weight[0];
    Queue.push({Dist[0], 0});
    uint64_t Best = Unreachable;
    while (!Queue.empty()) {
      auto [D, B] = Queue.top();
      Queue.pop();
      if (D != Dist[B] || D == Unreachable)
        continue;
      if (G.Blocks[B].Returns)
        Best = std::min(Best, D);
      for (uint32_t S : G.Blocks[B].Successors) {
        uint64_t N = add(D, Weight[S]);
        if (N < Dist[S]) {
          Dist[S] = N;
          Queue.push({N, S});
        }
      }
    }
    return Best;
  }

  DenseMap<GlobalValue::GUID, uint64_t>
  leastCosts(GlobalValue::GUID A, const DenseSet<GlobalValue::GUID> &Reached) {
    std::map<GlobalValue::GUID, SmallVector<GlobalValue::GUID, 0>> Callers;
    for (auto &[GUID, F] : Functions) {
      if (!Reached.contains(GUID))
        continue;
      for (const MeasurementGraph::Block &B : F.Graph.Blocks)
        for (const MeasurementGraph::Class &C : B.Classes)
          for (const MeasurementGraph::Call &Call : C.Calls)
            for (GlobalValue::GUID T : targets(Call))
              if (!is_contained(Callers[T], GUID))
                Callers[T].push_back(GUID);
    }
    DenseMap<GlobalValue::GUID, uint64_t> Final;
    using Item = std::pair<uint64_t, GlobalValue::GUID>;
    std::priority_queue<Item, std::vector<Item>, std::greater<Item>> Queue;
    DenseMap<GlobalValue::GUID, uint64_t> Tentative;
    auto Update = [&](GlobalValue::GUID GUID) {
      auto It = Functions.find(GUID);
      if (It == Functions.end() || !Reached.contains(GUID) ||
          Final.count(GUID))
        return;
      uint64_t Cost = leastReturn(It->second, A, Final);
      auto [Slot, Inserted] = Tentative.try_emplace(GUID, Unreachable);
      if (Inserted || Cost < Slot->second) {
        Slot->second = Cost;
        if (Cost != Unreachable)
          Queue.push({Cost, GUID});
      }
    };
    for (auto &[GUID, F] : Functions)
      Update(GUID);
    while (!Queue.empty()) {
      auto [Cost, GUID] = Queue.top();
      Queue.pop();
      if (Final.count(GUID) || Tentative.lookup(GUID) != Cost)
        continue;
      Final[GUID] = Cost;
      for (GlobalValue::GUID Caller : Callers[GUID])
        Update(Caller);
    }
    return Final;
  }

  struct Best {
    uint64_t Cost = Unreachable;
    GlobalValue::GUID Function = 0;
    uint32_t Iteration = 0;
    size_t Region = 0;
    SmallVector<uint32_t, 0> Path;
  };

  void iterationCost(const SolvedFunction &F, size_t R, const MeasurementGraph::Unit &U,
                     uint32_t J, std::optional<size_t> Acc,
                     const DenseMap<GlobalValue::GUID, uint64_t> &Least,
                     Best &Result) const {
    const MeasurementGraph &G = F.Graph;
    const MeasurementGraph::Region &Reg = G.Regions[R];
    size_t N = G.Blocks.size();
    SmallVector<uint64_t, 0> Weight(N, 0);
    SmallVector<bool, 0> HasJ(N, false), HasLater(N, false), InUnit(N, false);
    for (uint32_t B : U.Blocks)
      InUnit[B] = true;
    for (auto [B, Block] : enumerate(G.Blocks)) {
      for (const MeasurementGraph::Class &C : Block.Classes) {
        const auto &Share = C.Shares[R];
        auto Pos = find(Share, J);
        if (Pos == Share.end())
          continue;
        uint64_t Cost = classCost(G, Acc, C, Least);
        uint64_t Part = Cost;
        if (Cost != Unreachable) {
          uint64_t Count = Share.size();
          Part = Cost / Count +
                 (static_cast<uint64_t>(Pos - Share.begin()) < Cost % Count);
        }
        Weight[B] = add(Weight[B], Part);
      }
      for (uint32_t Id : Block.Present[R]) {
        HasJ[B] = HasJ[B] || Id == J;
        HasLater[B] =
            HasLater[B] || MeasurementGraph::isLater(Reg, Id, J);
      }
    }
    auto Advance = [&](unsigned P, uint32_t B) {
      if (P == BeforeIteration && HasJ[B])
        P = InIteration;
      if (P == InIteration && HasLater[B])
        P = AfterLater;
      return P;
    };
    using State = std::pair<uint32_t, unsigned>;
    std::map<State, uint64_t> Dist;
    std::map<State, State> Prev;
    using Item = std::pair<uint64_t, State>;
    std::priority_queue<Item, std::vector<Item>, std::greater<Item>> Queue;
    State Start{U.Header, Advance(U.Loop ? unsigned(InIteration)
                                         : unsigned(BeforeIteration),
                                  U.Header)};
    if (Weight[U.Header] == Unreachable)
      return;
    Dist[Start] = Weight[U.Header];
    Queue.push({Weight[U.Header], Start});
    uint64_t End = Unreachable;
    std::optional<State> EndState;
    auto Finish = [&](uint64_t Cost, State S) {
      if (Cost < End) {
        End = Cost;
        EndState = S;
      }
    };
    while (!Queue.empty()) {
      auto [D, S] = Queue.top();
      Queue.pop();
      if (Dist[S] != D)
        continue;
      auto [B, P] = S;
      if (!U.Loop && G.Blocks[B].Returns && P == AfterLater)
        Finish(D, S);
      for (uint32_t Succ : G.Blocks[B].Successors) {
        if (U.Loop && Succ == U.Header) {
          Finish(D, S);
          continue;
        }
        if (!InUnit[Succ]) {
          if (P == AfterLater)
            Finish(D, S);
          continue;
        }
        if (Weight[Succ] == Unreachable)
          continue;
        State Next{Succ, Advance(P, Succ)};
        uint64_t Cost = add(D, Weight[Succ]);
        auto It = Dist.find(Next);
        if (It == Dist.end() || Cost < It->second) {
          Dist[Next] = Cost;
          Prev[Next] = S;
          Queue.push({Cost, Next});
        }
      }
    }
    if (!EndState || End >= Result.Cost)
      return;
    Result.Cost = End;
    Result.Function = F.GUID;
    Result.Iteration = J;
    Result.Region = R;
    Result.Path.clear();
    for (State S = *EndState;; S = Prev[S]) {
      Result.Path.push_back(S.first);
      if (S == Start)
        break;
    }
    std::reverse(Result.Path.begin(), Result.Path.end());
  }

  std::optional<uint64_t> minIteration(size_t NamedIndex,
                                       const MeasurementNamedRegion &Named,
                                       const DenseSet<GlobalValue::GUID> &Reached,
                                       std::vector<MeasurementExternalCall> &External) {
    DenseMap<GlobalValue::GUID, uint64_t> Least =
        leastCosts(Named.Accumulator, Reached);
    Best Result;
    for (auto &[GUID, F] : Functions) {
      if (!Reached.contains(GUID))
        continue;
      std::optional<size_t> Acc = accumulatorIndex(F.Graph, Named.Accumulator);
      for (auto [R, Reg] : enumerate(F.Graph.Regions)) {
        if (!(Reg.Id == Named.Region))
          continue;
        for (auto [UnitIndex, U] : enumerate(Reg.Units))
          for (auto [J, It] : enumerate(Reg.Iterations))
            if (It.Unit == UnitIndex)
              iterationCost(F, R, U, J, Acc, Least, Result);
      }
    }
    if (Result.Cost == Unreachable)
      return std::nullopt;
    const MeasurementGraph &G = Functions.at(Result.Function).Graph;
    for (uint32_t B : Result.Path)
      for (const MeasurementGraph::Class &C : G.Blocks[B].Classes) {
        if (!is_contained(C.Shares[Result.Region], Result.Iteration))
          continue;
        for (const MeasurementGraph::Call &Call : C.Calls) {
          if (!targets(Call).empty())
            continue;
          External.push_back(
              {NamedIndex,
               Call.Kind == MeasurementGraph::CallKind::Direct
                   ? MeasurementExternalCall::Callee
                   : MeasurementExternalCall::EmptyIndirect,
               Result.Function, Call.Target});
        }
      }
    return Result.Cost;
  }
};

} // namespace

Expected<MeasurementSolution>
llvm::solveMeasurement(const ModuleSummaryIndex &Index,
                       ArrayRef<MeasurementNamedRegion> Named,
                       ArrayRef<GlobalValue::GUID> Exported) {
  Solver S(Index);
  MeasurementSolution Solution;

  SmallVector<GlobalValue::GUID, 0> Roots;
  for (const auto &Entry : Index)
    for (const auto &Summary : Entry.second.getSummaryList())
      if (const auto *FS = dyn_cast<FunctionSummary>(Summary.get());
          FS && !FS->measurementRoots().empty() &&
          !is_contained(Roots, Entry.first))
        Roots.push_back(Entry.first);
  sort(Roots);
  for (GlobalValue::GUID Root : Roots) {
    DenseSet<GlobalValue::GUID> Reached =
        computeMeasurementReachableFrom(Index, {Root}, Exported);
    if (Error E = S.load(Reached))
      return std::move(E);
    for (GlobalValue::GUID GUID : Reached)
      if (S.defined(GUID))
        Solution.Reach.push_back({GUID, Root});
  }
  sort(Solution.Reach);

  for (auto [NamedIndex, Region] : enumerate(Named)) {
    DenseSet<GlobalValue::GUID> Reached =
        computeMeasurementReachable(Index, Region.Accumulator, Exported);
    if (Error E = S.load(Reached))
      return std::move(E);
    Solution.MinIteration.push_back(
        S.minIteration(NamedIndex, Region, Reached, Solution.External));
  }
  return Solution;
}
