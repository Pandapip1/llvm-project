#ifndef LLVM_LIB_TRANSFORMS_UTILS_LOOPMEASUREMENT_H
#define LLVM_LIB_TRANSFORMS_UTILS_LOOPMEASUREMENT_H

#include "llvm/ADT/SetVector.h"
#include "llvm/Analysis/LoopInfo.h"
#include "llvm/IR/Instruction.h"
#include "llvm/IR/Metadata.h"

namespace llvm {

class LoopMeasurement {
  SmallSetVector<Metadata *, 4> Ordinals;

public:
  explicit LoopMeasurement(const Loop &L) {
    if (MDNode *LoopID = L.getLoopID()) {
      for (const MDOperand &Op : LoopID->operands()) {
        auto *Option = dyn_cast_if_present<MDTuple>(Op.get());
        if (Option && Option->getNumOperands() == 3 &&
            Option->getOperand(0).equalsStr("llvm.loop.measurement"))
          Ordinals.insert(Option->getOperand(2));
      }
    }
  }

  void cloneNestedLoops(ArrayRef<BasicBlock *> Blocks) const {
    Instruction::cloneMeasurementLoops(Blocks, Ordinals.getArrayRef());
  }

  void specialize(ArrayRef<BasicBlock *> Blocks, unsigned Factor,
                  unsigned Index, bool Complete) const {
    if (Ordinals.empty() || (!Complete && Factor == 1 && !Index))
      return;
    for (BasicBlock *BB : Blocks)
      for (Instruction &I : *BB)
        I.unrollMeasurement(Ordinals.getArrayRef(), Factor, Index, Complete);
  }
};

}

#endif
