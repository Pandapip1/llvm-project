#ifndef LLVM_TRANSFORMS_UTILS_LOOPMEASUREMENT_H
#define LLVM_TRANSFORMS_UTILS_LOOPMEASUREMENT_H

#include "llvm/ADT/SetVector.h"
#include "llvm/Analysis/LoopInfo.h"
#include "llvm/IR/Instruction.h"
#include "llvm/IR/Metadata.h"

namespace llvm {

class LoopMeasurement {
  SmallVector<MDTuple *, 4> Options;
  SmallSetVector<Metadata *, 4> Ordinals;

public:
  explicit LoopMeasurement(const Loop &L) {
    if (MDNode *LoopID = L.getLoopID()) {
      for (const MDOperand &Op : LoopID->operands()) {
        auto *Option = dyn_cast_if_present<MDTuple>(Op.get());
        if (Option && Option->getNumOperands() == 3 &&
            Option->getOperand(0).equalsStr("llvm.loop.measurement")) {
          Options.push_back(Option);
          Ordinals.insert(Option->getOperand(2));
        }
      }
    }
  }

  bool empty() const { return Ordinals.empty(); }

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

  void rebase(ArrayRef<BasicBlock *> Blocks, ArrayRef<Metadata *> Indices,
              Metadata *Offset) const {
    if (Ordinals.empty())
      return;
    for (BasicBlock *BB : Blocks)
      for (Instruction &I : *BB)
        I.rebaseMeasurement(Ordinals.getArrayRef(), Indices, Offset);
  }

  ArrayRef<Metadata *> ordinals() const { return Ordinals.getArrayRef(); }

  SmallVector<Metadata *, 4> bind(Loop &NewLoop) const {
    SmallVector<Metadata *, 4> Fresh;
    if (Ordinals.empty())
      return Fresh;
    LLVMContext &C = NewLoop.getHeader()->getContext();
    for (size_t I = 0; I != Ordinals.size(); ++I)
      Fresh.push_back(Instruction::createMeasurementOrdinal(C));
    bindTo(NewLoop, Fresh);
    return Fresh;
  }

  void bindTo(Loop &L, ArrayRef<Metadata *> Fresh) const {
    if (Ordinals.empty())
      return;
    LLVMContext &C = L.getHeader()->getContext();
    SmallVector<Metadata *, 4> Fields{nullptr};
    if (MDNode *LoopID = L.getLoopID())
      for (const MDOperand &Op : drop_begin(LoopID->operands())) {
        auto *Option = dyn_cast_if_present<MDTuple>(Op.get());
        if (!Option || Option->getNumOperands() != 3 ||
            !Option->getOperand(0).equalsStr("llvm.loop.measurement"))
          Fields.push_back(Op.get());
      }
    for (MDTuple *Option : Options)
      Fields.push_back(MDTuple::get(
          C, {Option->getOperand(0), Option->getOperand(1),
              Fresh[find(Ordinals, Option->getOperand(2)) - Ordinals.begin()]}));
    MDNode *LoopID = MDNode::getDistinct(C, Fields);
    LoopID->replaceOperandWith(0, LoopID);
    L.setLoopID(LoopID);
  }
};

} // namespace llvm

#endif
