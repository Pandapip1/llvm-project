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
// trip count n as n times the loop body's cost. Adds each byte call's
// !measurement.byte_cost times its length before the call.
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_TRANSFORMS_INSTRUMENTATION_MEASUREMENTPLACEMENT_H
#define LLVM_TRANSFORMS_INSTRUMENTATION_MEASUREMENTPLACEMENT_H

#include "llvm/ADT/SmallVector.h"
#include "llvm/IR/PassManager.h"
#include "llvm/Support/Compiler.h"
#include "llvm/Support/Error.h"
#include <optional>

namespace llvm {

class BasicBlock;
class CallBase;
class Function;
class Module;
class TargetLibraryInfo;
class Value;

/// A call the placement prices per byte: an llvm.memcpy, llvm.memmove or
/// llvm.memset intrinsic, or a libc memcpy, memmove, memset, memcmp or bcmp
/// call. Source is null for memset.
struct MeasurementByteCall {
  enum KindTy { Copy, Move, Set, Compare };
  KindTy Kind;
  Value *Length;
  Value *Source;
  Value *Dest;
};

LLVM_ABI std::optional<MeasurementByteCall>
getMeasurementByteCall(CallBase &Call, const TargetLibraryInfo &TLI);

/// A function of the scratch module and its blocks that execute once per byte.
struct MeasurementByteLoop {
  Function *F;
  SmallVector<BasicBlock *, 1> Blocks;
};

/// The equivalent byte loops byte calls are priced with: LowerMemIntrinsics'
/// expansions of memcpy, memmove (both directions) and memset under the
/// DataLayout-only TargetTransformInfo, and a byte loop comparing two buffers
/// without an early exit for memcmp and bcmp.
struct MeasurementByteLoops {
  MeasurementByteLoop Copy;
  MeasurementByteLoop MoveForward;
  MeasurementByteLoop MoveBackward;
  MeasurementByteLoop Set;
  MeasurementByteLoop Compare;
};

/// Builds the byte loops as new functions of \p M, which supplies the
/// DataLayout. Fails when an expansion does not move one byte per iteration of
/// a single loop.
LLVM_ABI Expected<MeasurementByteLoops> buildMeasurementByteLoops(Module &M);

class MeasurementPlacementPass
    : public PassInfoMixin<MeasurementPlacementPass> {
public:
  PreservedAnalyses run(Function &F, FunctionAnalysisManager &AM);
};

} // namespace llvm

#endif // LLVM_TRANSFORMS_INSTRUMENTATION_MEASUREMENTPLACEMENT_H
