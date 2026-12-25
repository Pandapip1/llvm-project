//===- LoopMeasurementTest.cpp - Unit tests for loop measurement binding --===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "llvm/Transforms/Utils/LoopMeasurement.h"
#include "llvm/Analysis/LoopInfo.h"
#include "llvm/AsmParser/Parser.h"
#include "llvm/IR/Dominators.h"
#include "llvm/IR/MeasurementMetadata.h"
#include "llvm/IR/Module.h"
#include "llvm/IR/Verifier.h"
#include "llvm/Support/SourceMgr.h"
#include "llvm/Testing/Support/Error.h"
#include "gtest/gtest.h"

using namespace llvm;

namespace {

const char *NestedLoops = R"(
declare void @g()
declare i32 @pers(...)

define void @f(i1 %c) personality ptr @pers {
entry:
  br label %outer

outer:
  %i = phi i32 [ 0, %entry ], [ %i1, %cont ], [ %i1, %done ]
  %i1 = add i32 %i, 1
  br label %inner

inner:
  %j = phi i32 [ 0, %outer ], [ %j1, %inner ], [ %j1, %call ]
  %j1 = add i32 %j, 1
  switch i32 %j1, label %call [
    i32 3, label %inner
    i32 5, label %cont
    i32 9, label %done
  ]

call:
  invoke void @g() to label %inner unwind label %lp

cont:
  br label %outer, !llvm.loop !0

done:
  br i1 %c, label %outer, label %exit

lp:
  %x = landingpad { ptr, i32 } cleanup
  resume { ptr, i32 } %x

exit:
  ret void
}

!0 = distinct !{!0, !1}
!1 = !{!"llvm.loop.unroll.disable"}
)";

BasicBlock *block(Function &F, StringRef Name) {
  for (BasicBlock &BB : F)
    if (BB.getName() == Name)
      return &BB;
  return nullptr;
}

Metadata *regionID(LLVMContext &C, uint64_t Value) {
  return ConstantAsMetadata::get(ConstantInt::get(Type::getInt128Ty(C), Value));
}

bool hasOption(MDNode *LoopID, StringRef Name) {
  return any_of(drop_begin(LoopID->operands()), [&](const MDOperand &Op) {
    auto *Option = dyn_cast<MDTuple>(Op.get());
    return Option && Option->getNumOperands() == 1 &&
           Option->getOperand(0).equalsStr(Name);
  });
}

bool hasMeasurement(MDNode *LoopID, Metadata *Region, MDTuple *Ordinal) {
  return any_of(drop_begin(LoopID->operands()), [&](const MDOperand &Op) {
    auto *Option = dyn_cast<MDTuple>(Op.get());
    return Option && Option->getNumOperands() == 3 &&
           Option->getOperand(0).equalsStr("llvm.loop.measurement") &&
           Option->getOperand(1) == Region && Option->getOperand(2) == Ordinal;
  });
}

TEST(LoopMeasurementTest, BindsEveryLatchOfMarkedHeaders) {
  LLVMContext C;
  SMDiagnostic Err;
  std::unique_ptr<Module> M = parseAssemblyString(NestedLoops, Err, C);
  ASSERT_TRUE(M);
  Function &F = *M->getFunction("f");
  Metadata *OuterRegion = regionID(C, 1);
  Metadata *InnerRegion = regionID(C, 2);
  MDTuple *OuterOrdinal = measurement::leaf(C, measurement::Op::Ordinal);
  MDTuple *InnerOrdinal = measurement::leaf(C, measurement::Op::Ordinal);

  ASSERT_THAT_ERROR(
      bindMeasurementLoops(F, {{block(F, "outer"), OuterRegion, OuterOrdinal},
                               {block(F, "inner"), InnerRegion, InnerOrdinal}}),
      Succeeded());

  DominatorTree DT(F);
  LoopInfo LI(DT);
  Loop *Outer = LI.getLoopFor(block(F, "outer"));
  Loop *Inner = LI.getLoopFor(block(F, "inner"));
  ASSERT_NE(Outer, Inner);
  MDNode *OuterID = Outer->getLoopID();
  MDNode *InnerID = Inner->getLoopID();
  ASSERT_TRUE(OuterID);
  ASSERT_TRUE(InnerID);
  for (StringRef Latch : {"cont", "done"})
    EXPECT_EQ(OuterID, block(F, Latch)->getTerminator()->getMetadata(
                           LLVMContext::MD_loop));
  for (StringRef Latch : {"inner", "call"})
    EXPECT_EQ(InnerID, block(F, Latch)->getTerminator()->getMetadata(
                           LLVMContext::MD_loop));
  EXPECT_TRUE(hasMeasurement(OuterID, OuterRegion, OuterOrdinal));
  EXPECT_TRUE(hasOption(OuterID, "llvm.loop.unroll.disable"));
  EXPECT_FALSE(hasMeasurement(OuterID, InnerRegion, InnerOrdinal));
  EXPECT_TRUE(hasMeasurement(InnerID, InnerRegion, InnerOrdinal));
  EXPECT_FALSE(hasMeasurement(InnerID, OuterRegion, OuterOrdinal));
  EXPECT_FALSE(hasOption(InnerID, "llvm.loop.unroll.disable"));
  EXPECT_FALSE(verifyFunction(F, &errs()));
}

TEST(LoopMeasurementTest, DistinctCopiesOfOneRegion) {
  LLVMContext C;
  SMDiagnostic Err;
  std::unique_ptr<Module> M = parseAssemblyString(NestedLoops, Err, C);
  ASSERT_TRUE(M);
  Function &F = *M->getFunction("f");
  Metadata *Region = regionID(C, 1);
  MDTuple *First = measurement::leaf(C, measurement::Op::Ordinal);
  MDTuple *Second = measurement::leaf(C, measurement::Op::Ordinal);

  ASSERT_THAT_ERROR(
      bindMeasurementLoops(F, {{block(F, "outer"), Region, First},
                               {block(F, "inner"), Region, Second}}),
      Succeeded());

  DominatorTree DT(F);
  LoopInfo LI(DT);
  EXPECT_TRUE(hasMeasurement(LI.getLoopFor(block(F, "outer"))->getLoopID(),
                             Region, First));
  EXPECT_TRUE(hasMeasurement(LI.getLoopFor(block(F, "inner"))->getLoopID(),
                             Region, Second));
  EXPECT_FALSE(verifyFunction(F, &errs()));
}

TEST(LoopMeasurementTest, MarkedBlockThatHeadsNoLoop) {
  LLVMContext C;
  SMDiagnostic Err;
  std::unique_ptr<Module> M = parseAssemblyString(NestedLoops, Err, C);
  ASSERT_TRUE(M);
  Function &F = *M->getFunction("f");
  MDTuple *Ordinal = measurement::leaf(C, measurement::Op::Ordinal);

  EXPECT_THAT_ERROR(
      bindMeasurementLoops(F, {{block(F, "call"), regionID(C, 1), Ordinal}}),
      FailedWithMessage("measurement loop header 'call' in 'f' is not the "
                        "header of a loop"));
  EXPECT_THAT_ERROR(
      bindMeasurementLoops(F, {{block(F, "exit"), regionID(C, 1), Ordinal}}),
      FailedWithMessage("measurement loop header 'exit' in 'f' is not the "
                        "header of a loop"));
  for (BasicBlock &BB : F)
    EXPECT_EQ(&BB == block(F, "cont"),
              BB.getTerminator()->hasMetadata(LLVMContext::MD_loop));
}

} // namespace
