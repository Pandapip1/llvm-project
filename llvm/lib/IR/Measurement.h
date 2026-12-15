#ifndef LLVM_LIB_IR_MEASUREMENT_H
#define LLVM_LIB_IR_MEASUREMENT_H

#include "llvm/ADT/SmallVector.h"
#include "llvm/IR/Metadata.h"

namespace llvm::measurement {

inline MDTuple *canonicalTuple(const MDTuple *Tuple) {
  SmallVector<Metadata *, 4> Values;
  for (Metadata *Value : Tuple->operands()) {
    if (auto *Nested = dyn_cast<MDTuple>(Value))
      Value = canonicalTuple(Nested);
    Values.push_back(Value);
  }
  return MDTuple::get(Tuple->getContext(), Values);
}

inline MDTuple *origin(const MDTuple *Record) {
  return MDTuple::get(Record->getContext(),
                      {Record->getOperand(0), Record->getOperand(1),
                       canonicalTuple(cast<MDTuple>(Record->getOperand(2)))});
}

}

#endif
