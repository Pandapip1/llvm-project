//===- MeasurementSolve.h - Least iteration costs of named regions -*- C++ -*-//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Solves the priced-graph summaries of a whole program: each function's least
// entry-to-return cost, bottom-up, the least cost of one full source iteration
// of each named region, and the roots that reach each function.
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_TRANSFORMS_INSTRUMENTATION_MEASUREMENTSOLVE_H
#define LLVM_TRANSFORMS_INSTRUMENTATION_MEASUREMENTSOLVE_H

#include "llvm/ADT/ArrayRef.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/Analysis/MeasurementGraph.h"
#include "llvm/IR/GlobalValue.h"
#include "llvm/Support/Compiler.h"
#include "llvm/Support/Error.h"
#include <optional>
#include <utility>
#include <vector>

namespace llvm {

class ModuleSummaryIndex;

struct MeasurementNamedRegion {
  GlobalValue::GUID Accumulator;
  MeasurementRegionId Region;
};

struct MeasurementExternalCall {
  enum KindTy { Callee, EmptyIndirect };
  size_t Named;
  KindTy Kind;
  GlobalValue::GUID Function;
  uint64_t Target;
};

struct MeasurementSolution {
  SmallVector<std::optional<uint64_t>, 1> MinIteration;
  std::vector<MeasurementExternalCall> External;
  std::vector<std::pair<GlobalValue::GUID, GlobalValue::GUID>> Reach;
};

LLVM_ABI Expected<MeasurementSolution>
solveMeasurement(const ModuleSummaryIndex &Index,
                 ArrayRef<MeasurementNamedRegion> Named,
                 ArrayRef<GlobalValue::GUID> Exported);

} // namespace llvm

#endif // LLVM_TRANSFORMS_INSTRUMENTATION_MEASUREMENTSOLVE_H
