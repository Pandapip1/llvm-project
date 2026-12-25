//===- MeasurementReachability.cpp - Functions reachable from roots -------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "llvm/Transforms/Instrumentation/MeasurementReachability.h"
#include "llvm/ADT/DenseMap.h"
#include "llvm/ADT/STLExtras.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/IR/ModuleSummaryIndex.h"

using namespace llvm;

MeasurementAddressTaken
MeasurementAddressTaken::collect(const ModuleSummaryIndex &Index) {
  DenseSet<GlobalValue::GUID> Referenced;
  for (const auto &Entry : Index)
    for (const auto &Summary : Entry.second.getSummaryList())
      for (ValueInfo Ref : Summary->refs())
        Referenced.insert(Ref.getGUID());

  MeasurementAddressTaken Taken;
  for (GlobalValue::GUID GUID : Referenced) {
    ValueInfo VI = Index.getValueInfo(GUID);
    if (!VI)
      continue;
    DenseSet<uint64_t> Types;
    bool IsFunction = false;
    bool AnyType = false;
    for (const auto &Summary : VI.getSummaryList()) {
      const auto *FS = dyn_cast<FunctionSummary>(Summary->getBaseObject());
      if (!FS)
        continue;
      IsFunction = true;
      if (const auto &Signature = FS->signatureTypes())
        Types.insert(Signature->Function);
      else
        AnyType = true;
    }
    if (!IsFunction)
      continue;
    Taken.All.push_back(GUID);
    if (AnyType)
      Taken.AnyType.push_back(GUID);
    for (uint64_t Type : Types)
      Taken.ByType[Type].push_back(GUID);
  }
  return Taken;
}

SmallVector<GlobalValue::GUID, 0>
MeasurementAddressTaken::targets(uint64_t Type) const {
  SmallVector<GlobalValue::GUID, 0> Targets;
  if (auto It = ByType.find(Type); It != ByType.end())
    append_range(Targets, It->second);
  for (GlobalValue::GUID GUID : AnyType)
    if (!is_contained(Targets, GUID))
      Targets.push_back(GUID);
  return Targets;
}

DenseSet<GlobalValue::GUID>
llvm::computeMeasurementReachable(const ModuleSummaryIndex &Index,
                                  GlobalValue::GUID Accumulator,
                                  ArrayRef<GlobalValue::GUID> Exported) {
  SmallVector<GlobalValue::GUID, 0> Roots;
  for (const auto &Entry : Index)
    for (const auto &Summary : Entry.second.getSummaryList())
      if (const auto *FS = dyn_cast<FunctionSummary>(Summary.get());
          FS && is_contained(FS->measurementRoots(), Accumulator))
        Roots.push_back(Entry.first);
  return computeMeasurementReachableFrom(Index, Roots, Exported);
}

DenseSet<GlobalValue::GUID>
llvm::computeMeasurementReachableFrom(const ModuleSummaryIndex &Index,
                                      ArrayRef<GlobalValue::GUID> Roots,
                                      ArrayRef<GlobalValue::GUID> Exported) {
  MeasurementAddressTaken Taken = MeasurementAddressTaken::collect(Index);
  DenseSet<GlobalValue::GUID> Reached;
  SmallVector<GlobalValue::GUID, 0> Worklist;
  auto Reach = [&](GlobalValue::GUID GUID) {
    if (Reached.insert(GUID).second)
      Worklist.push_back(GUID);
  };
  auto ReachAll = [&](ArrayRef<GlobalValue::GUID> GUIDs) {
    for (GlobalValue::GUID GUID : GUIDs)
      Reach(GUID);
  };
  bool ReachedOutside = false;
  auto ReachOutside = [&] {
    if (std::exchange(ReachedOutside, true))
      return;
    ReachAll(Taken.All);
    ReachAll(Exported);
  };
  auto ReachType = [&](uint64_t Type) { ReachAll(Taken.targets(Type)); };

  ReachAll(Roots);
  while (!Worklist.empty()) {
    ValueInfo VI = Index.getValueInfo(Worklist.pop_back_val());
    if (!VI || VI.getSummaryList().empty()) {
      ReachOutside();
      continue;
    }
    for (const auto &Summary : VI.getSummaryList()) {
      if (const auto *AS = dyn_cast<AliasSummary>(Summary.get())) {
        Reach(AS->getAliaseeGUID());
        continue;
      }
      const auto *FS = dyn_cast<FunctionSummary>(Summary.get());
      if (!FS)
        continue;
      for (const auto &Call : FS->calls())
        Reach(Call.first.getGUID());
      if (const auto &Signature = FS->signatureTypes()) {
        for (uint64_t Type : Signature->IndirectCalls)
          ReachType(Type);
      } else if (FS->fflags().HasUnknownCall) {
        ReachAll(Taken.All);
      }
    }
  }
  return Reached;
}
