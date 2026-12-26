#ifndef LLVM_IR_MEASUREMENTMETADATA_H
#define LLVM_IR_MEASUREMENTMETADATA_H

#include "llvm/ADT/DenseMap.h"
#include "llvm/ADT/STLExtras.h"
#include "llvm/ADT/STLFunctionalExtras.h"
#include "llvm/ADT/SetVector.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/IR/Constants.h"
#include "llvm/IR/Metadata.h"
#include "llvm/Support/Compiler.h"

namespace llvm::measurement {

enum class Op : uint8_t {
  Ordinal,
  Natural,
  Add,
  Multiply,
  Offset,
  Lanes,
  VScale
};

inline MDTuple *expression(LLVMContext &C, Op Code, ArrayRef<Metadata *> Args) {
  auto *ID = ConstantInt::get(Type::getInt8Ty(C), static_cast<uint8_t>(Code));
  SmallVector<Metadata *, 4> Fields{ConstantAsMetadata::get(ID)};
  append_range(Fields, Args);
  return MDTuple::get(C, Fields);
}

inline MDTuple *vscale(LLVMContext &C) { return expression(C, Op::VScale, {}); }

inline MDTuple *lanes(LLVMContext &C, MDTuple *Count) {
  return expression(C, Op::Lanes, {Count});
}

inline MDTuple *natural(LLVMContext &C, unsigned Value) {
  auto *Int = ConstantInt::get(Type::getInt32Ty(C), Value);
  return expression(C, Op::Natural, {ConstantAsMetadata::get(Int)});
}

inline bool isLeaf(const MDTuple *T, Op Code) {
  if (!T->isDistinct() || T->getNumOperands() != 1)
    return false;
  auto *ID = mdconst::dyn_extract_or_null<ConstantInt>(T->getOperand(0));
  return ID && ID->getBitWidth() == 8 &&
         ID->getZExtValue() == static_cast<unsigned>(Code);
}

inline bool isOrdinal(const MDTuple *T) { return isLeaf(T, Op::Ordinal); }

inline bool isOffset(const MDTuple *T) { return isLeaf(T, Op::Offset); }

inline MDTuple *leaf(LLVMContext &C, Op Code) {
  auto *ID = ConstantInt::get(Type::getInt8Ty(C), static_cast<uint8_t>(Code));
  return MDTuple::getDistinct(C, {ConstantAsMetadata::get(ID)});
}

inline MDTuple *mapTuples(const MDTuple *Root,
                          function_ref<MDTuple *(MDTuple *)> Rewrite) {
  DenseMap<const MDTuple *, MDTuple *> Mapped;
  SmallVector<std::pair<const MDTuple *, bool>, 8> Work{{Root, false}};
  while (!Work.empty()) {
    auto [Tuple, Exit] = Work.pop_back_val();
    if (Mapped.contains(Tuple))
      continue;
    if (isOrdinal(Tuple) || isOffset(Tuple)) {
      Mapped[Tuple] = Rewrite(const_cast<MDTuple *>(Tuple));
      continue;
    }
    if (!Exit) {
      Work.emplace_back(Tuple, true);
      for (Metadata *Value : Tuple->operands())
        if (auto *Nested = dyn_cast<MDTuple>(Value))
          Work.emplace_back(Nested, false);
      continue;
    }
    SmallVector<Metadata *, 4> Values;
    for (Metadata *Value : Tuple->operands()) {
      if (auto *Nested = dyn_cast<MDTuple>(Value))
        Value = Mapped.at(Nested);
      Values.push_back(Value);
    }
    Mapped[Tuple] = Rewrite(MDTuple::get(Tuple->getContext(), Values));
  }
  return Mapped.at(Root);
}

inline MDTuple *canonicalTuple(const MDTuple *Tuple) {
  return mapTuples(Tuple, [](MDTuple *T) { return T; });
}

inline MDTuple *origin(const MDTuple *Record) {
  SmallVector<Metadata *, 4> Key(Record->operands().drop_back());
  Key.back() = canonicalTuple(cast<MDTuple>(Key.back()));
  return MDTuple::get(Record->getContext(), Key);
}

inline bool isNatural(const MDTuple *T, uint64_t Value) {
  if (T->getNumOperands() != 2)
    return false;
  auto *Code = mdconst::dyn_extract_or_null<ConstantInt>(T->getOperand(0));
  auto *N = mdconst::dyn_extract_or_null<ConstantInt>(T->getOperand(1));
  return Code && N && Code->getZExtValue() == static_cast<unsigned>(Op::Natural) &&
         N->getZExtValue() == Value;
}

inline MDTuple *simplify(MDTuple *T) {
  if (T->isDistinct() || T->getNumOperands() == 0)
    return T;
  auto *Code = mdconst::dyn_extract_or_null<ConstantInt>(T->getOperand(0));
  if (!Code || Code->getBitWidth() != 8)
    return T;
  auto Operand = [&](unsigned I) { return cast<MDTuple>(T->getOperand(I)); };
  switch (static_cast<Op>(Code->getZExtValue())) {
  case Op::Add:
    if (isNatural(Operand(1), 0))
      return Operand(2);
    if (isNatural(Operand(2), 0))
      return Operand(1);
    return T;
  case Op::Multiply:
    if (isNatural(Operand(1), 1))
      return Operand(2);
    if (isNatural(Operand(2), 1))
      return Operand(1);
    return T;
  case Op::Lanes:
    if (isNatural(Operand(1), 1))
      return natural(T->getContext(), 0);
    return T;
  default:
    return T;
  }
}

inline MDTuple *rewritePoints(MDNode *List,
                              function_ref<MDTuple *(MDTuple *)> Rewrite) {
  LLVMContext &C = List->getContext();
  SmallVector<Metadata *, 4> Records;
  for (Metadata *Value : List->operands()) {
    auto *Record = cast<MDTuple>(Value);
    auto *Set = cast<MDTuple>(Record->operands().back());
    SmallSetVector<Metadata *, 4> Points;
    for (Metadata *Point : Set->operands())
      Points.insert(mapTuples(cast<MDTuple>(Point), Rewrite));
    SmallVector<Metadata *, 4> Fields(Record->operands().drop_back());
    Fields.push_back(MDTuple::get(C, Points.getArrayRef()));
    Records.push_back(MDTuple::get(C, Fields));
  }
  return MDTuple::get(C, Records);
}

LLVM_ABI MDNode *unionRecords(MDNode *A, MDNode *B);

}

#endif
