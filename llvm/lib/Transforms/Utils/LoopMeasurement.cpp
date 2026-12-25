//===- LoopMeasurement.cpp - Bind source loops to physical loops ----------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "llvm/Transforms/Utils/LoopMeasurement.h"
#include "llvm/ADT/MapVector.h"
#include "llvm/IR/Dominators.h"
#include "llvm/IR/Function.h"

using namespace llvm;

Error llvm::bindMeasurementLoops(Function &F,
                                 ArrayRef<MeasurementLoopHeader> Headers) {
  if (Headers.empty())
    return Error::success();
  LLVMContext &C = F.getContext();
  DominatorTree DT(F);
  LoopInfo LI(DT);
  MapVector<Loop *, SmallSetVector<Metadata *, 4>> Options;
  for (const MeasurementLoopHeader &Marked : Headers) {
    Loop *L = LI.getLoopFor(Marked.Header);
    if (!L || L->getHeader() != Marked.Header)
      return createStringError("measurement loop header '" +
                               Marked.Header->getName() + "' in '" +
                               F.getName() + "' is not the header of a loop");
    Options[L].insert(
        MDTuple::get(C, {MDString::get(C, "llvm.loop.measurement"),
                         Marked.Region, Marked.Ordinal}));
  }
  for (auto &[L, Measurements] : Options) {
    SmallVector<BasicBlock *, 4> Latches;
    L->getLoopLatches(Latches);
    SmallSetVector<Metadata *, 4> Fields;
    for (BasicBlock *Latch : Latches)
      if (MDNode *ID = Latch->getTerminator()->getMetadata(LLVMContext::MD_loop))
        Fields.insert(std::next(ID->op_begin()), ID->op_end());
    Fields.insert_range(Measurements);
    SmallVector<Metadata *, 4> Operands{nullptr};
    append_range(Operands, Fields);
    MDNode *LoopID = MDNode::getDistinct(C, Operands);
    LoopID->replaceOperandWith(0, LoopID);
    for (BasicBlock *Latch : Latches)
      Latch->getTerminator()->setMetadata(LLVMContext::MD_loop, LoopID);
  }
  return Error::success();
}
