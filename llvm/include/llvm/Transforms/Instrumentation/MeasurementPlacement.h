//===- MeasurementPlacement.h - Place measurement accumulator adds -*- C++ -*-//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Adds each block's !measurement.block_cost to its accumulators: once per
// execution of the block, or once before a single-path loop with an exact
// trip count n as n times the loop body's cost.
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_TRANSFORMS_INSTRUMENTATION_MEASUREMENTPLACEMENT_H
#define LLVM_TRANSFORMS_INSTRUMENTATION_MEASUREMENTPLACEMENT_H

#include "llvm/IR/PassManager.h"

namespace llvm {

class MeasurementPlacementPass
    : public PassInfoMixin<MeasurementPlacementPass> {
public:
  PreservedAnalyses run(Function &F, FunctionAnalysisManager &AM);
};

} // namespace llvm

#endif // LLVM_TRANSFORMS_INSTRUMENTATION_MEASUREMENTPLACEMENT_H
