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
#include "llvm/ADT/DenseSet.h"
#include "llvm/IR/GlobalValue.h"
#include "llvm/Support/Compiler.h"

namespace llvm {

class ModuleSummaryIndex;

LLVM_ABI DenseSet<GlobalValue::GUID>
computeMeasurementReachable(const ModuleSummaryIndex &Index,
                            ArrayRef<GlobalValue::GUID> Roots,
                            ArrayRef<GlobalValue::GUID> Exported);

} // namespace llvm

#endif
