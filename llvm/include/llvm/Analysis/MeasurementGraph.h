//===- MeasurementGraph.h - Priced block graphs of measured functions -*- C++ -*-//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// The priced block graph of a function after pricing (!measurement.block_cost
// and !measurement.class_cost), as carried by its summary: cost classes per
// block with their calls, and for each region named by
// !llvm.measurement.min_iteration the source iterations each class is shared
// by.
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_ANALYSIS_MEASUREMENTGRAPH_H
#define LLVM_ANALYSIS_MEASUREMENTGRAPH_H

#include "llvm/ADT/ArrayRef.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/Support/Compiler.h"
#include "llvm/Support/Error.h"
#include <cstdint>
#include <optional>
#include <utility>
#include <vector>

namespace llvm {

class BasicBlock;
class Function;
class Instruction;

struct MeasurementRegionId {
  uint64_t High;
  uint64_t Low;
  friend bool operator==(const MeasurementRegionId &L,
                         const MeasurementRegionId &R) {
    return L.High == R.High && L.Low == R.Low;
  }
  friend bool operator!=(const MeasurementRegionId &L,
                         const MeasurementRegionId &R) {
    return !(L == R);
  }
};

struct MeasurementGraph {
  enum class CallKind : uint64_t { Direct, Indirect };

  struct Call {
    CallKind Kind;
    uint64_t Target;
  };

  struct Class {
    SmallVector<uint64_t, 1> Costs;
    SmallVector<Call, 0> Calls;
    SmallVector<SmallVector<uint32_t, 1>, 1> Shares;
  };

  struct Block {
    SmallVector<uint32_t, 2> Successors;
    bool Returns = false;
    SmallVector<Class, 1> Classes;
    SmallVector<SmallVector<uint32_t, 1>, 1> Present;
  };

  struct Unit {
    bool Loop;
    uint32_t Header;
    SmallVector<uint32_t, 4> Blocks;
  };

  struct Key {
    uint32_t Context;
    SmallVector<std::pair<uint32_t, uint64_t>, 1> Terms;
  };

  struct Iteration {
    uint32_t Unit;
    uint32_t Key;
    uint64_t Constant;
  };

  struct Region {
    MeasurementRegionId Id;
    SmallVector<Unit, 1> Units;
    SmallVector<Key, 1> Keys;
    SmallVector<Iteration, 2> Iterations;
  };

  SmallVector<uint64_t, 1> Accumulators;
  SmallVector<Block, 4> Blocks;
  SmallVector<Region, 0> Regions;

  LLVM_ABI static bool isLater(const Region &R, uint32_t Later,
                               uint32_t Earlier);

  LLVM_ABI std::vector<uint64_t> encode() const;
  LLVM_ABI static Expected<MeasurementGraph> decode(ArrayRef<uint64_t> Words);
};

/// The instructions of each block that the solve prices together: one list of
/// instructions per cost class, in order of first appearance. A block with a
/// single class is priced by its !measurement.block_cost alone.
using MeasurementCostClasses =
    SmallVector<std::pair<const BasicBlock *,
                          SmallVector<SmallVector<const Instruction *, 4>, 1>>,
                0>;

LLVM_ABI Expected<MeasurementCostClasses>
computeMeasurementCostClasses(const Function &F);

/// The priced graph of \p F, or std::nullopt when \p F carries no
/// !measurement.block_cost.
LLVM_ABI Expected<std::optional<MeasurementGraph>>
buildMeasurementGraph(const Function &F);

} // namespace llvm

#endif // LLVM_ANALYSIS_MEASUREMENTGRAPH_H
