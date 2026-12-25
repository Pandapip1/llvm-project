//===- MeasurementReachability.h - Functions reachable from roots ---------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_TRANSFORMS_INSTRUMENTATION_MEASUREMENTREACHABILITY_H
#define LLVM_TRANSFORMS_INSTRUMENTATION_MEASUREMENTREACHABILITY_H

#include "llvm/ADT/ArrayRef.h"
#include "llvm/ADT/DenseMap.h"
#include "llvm/ADT/DenseSet.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/IR/GlobalValue.h"
#include "llvm/Support/Compiler.h"

namespace llvm {

class ModuleSummaryIndex;

/// Functions whose address is taken, by signature type id.
struct MeasurementAddressTaken {
  DenseMap<uint64_t, SmallVector<GlobalValue::GUID, 0>> ByType;
  SmallVector<GlobalValue::GUID, 0> AnyType;
  SmallVector<GlobalValue::GUID, 0> All;

  LLVM_ABI static MeasurementAddressTaken
  collect(const ModuleSummaryIndex &Index);

  /// The possible targets of an indirect call of signature type \p Type.
  LLVM_ABI SmallVector<GlobalValue::GUID, 0> targets(uint64_t Type) const;
};

LLVM_ABI DenseSet<GlobalValue::GUID>
computeMeasurementReachable(const ModuleSummaryIndex &Index,
                            GlobalValue::GUID Accumulator,
                            ArrayRef<GlobalValue::GUID> Exported);

LLVM_ABI DenseSet<GlobalValue::GUID>
computeMeasurementReachableFrom(const ModuleSummaryIndex &Index,
                                ArrayRef<GlobalValue::GUID> Roots,
                                ArrayRef<GlobalValue::GUID> Exported);

} // namespace llvm

#endif
