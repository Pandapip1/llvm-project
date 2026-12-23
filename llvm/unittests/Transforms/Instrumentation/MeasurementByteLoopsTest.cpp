//===- MeasurementByteLoopsTest.cpp ---------------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "llvm/Transforms/Instrumentation/MeasurementPlacement.h"
#include "llvm/Analysis/LoopInfo.h"
#include "llvm/Analysis/TargetLibraryInfo.h"
#include "llvm/AsmParser/Parser.h"
#include "llvm/IR/DerivedTypes.h"
#include "llvm/IR/Dominators.h"
#include "llvm/IR/InstIterator.h"
#include "llvm/IR/Instructions.h"
#include "llvm/IR/LLVMContext.h"
#include "llvm/IR/Module.h"
#include "llvm/IR/Verifier.h"
#include "llvm/Support/SourceMgr.h"
#include "llvm/Testing/Support/Error.h"
#include "gtest/gtest.h"

using namespace llvm;

namespace {

constexpr char Calls[] = R"IR(
target datalayout = "e-m:e-i64:64-n8:16:32:64-S128"
target triple = "x86_64-unknown-linux-gnu"

declare ptr @memcpy(ptr, ptr, i64)
declare ptr @memmove(ptr, ptr, i64)
declare ptr @memset(ptr, i32, i64)
declare i32 @memcmp(ptr, ptr, i64)
declare i32 @bcmp(ptr, ptr, i64)
declare void @other(ptr, ptr, i64)

define void @calls(ptr %d, ptr %s, i64 %n) {
  call void @llvm.memcpy.p0.p0.i64(ptr %d, ptr %s, i64 %n, i1 false)
  call void @llvm.memmove.p0.p0.i64(ptr %d, ptr %s, i64 %n, i1 false)
  call void @llvm.memset.p0.i64(ptr %d, i8 0, i64 %n, i1 false)
  call void @llvm.experimental.memset.pattern.p0.i32.i64(ptr %d, i32 7, i64 %n, i1 false)
  call ptr @memcpy(ptr %d, ptr %s, i64 %n)
  call ptr @memmove(ptr %d, ptr %s, i64 %n)
  call ptr @memset(ptr %d, i32 0, i64 %n)
  call i32 @memcmp(ptr %d, ptr %s, i64 %n)
  call i32 @bcmp(ptr %d, ptr %s, i64 %n)
  call void @other(ptr %d, ptr %s, i64 %n)
  ret void
}
)IR";

std::unique_ptr<Module> parse(LLVMContext &Ctx, const char *IR) {
  SMDiagnostic Err;
  std::unique_ptr<Module> M = parseAssemblyString(IR, Err, Ctx);
  if (!M)
    Err.print("MeasurementByteLoopsTest", errs());
  return M;
}

TEST(MeasurementByteCallTest, ClassifiesIntrinsicsAndLibcCalls) {
  LLVMContext Ctx;
  std::unique_ptr<Module> M = parse(Ctx, Calls);
  ASSERT_TRUE(M);
  Function &F = *M->getFunction("calls");
  TargetLibraryInfoImpl TLII(M->getTargetTriple());
  TargetLibraryInfo TLI(TLII, &F);
  Value *Dest = F.getArg(0);
  Value *Source = F.getArg(1);
  Value *Length = F.getArg(2);
  using Kind = MeasurementByteCall::KindTy;
  const std::optional<Kind> Kinds[] = {
      Kind::Copy, Kind::Move, Kind::Set,     Kind::SetPattern, Kind::Copy,
      Kind::Move, Kind::Set,  Kind::Compare, Kind::Compare,    std::nullopt};
  SmallVector<CallBase *> CallSites;
  for (Instruction &I : instructions(F))
    if (auto *CB = dyn_cast<CallBase>(&I))
      CallSites.push_back(CB);
  ASSERT_EQ(CallSites.size(), std::size(Kinds));
  for (auto [CB, Want] : zip_equal(CallSites, Kinds)) {
    std::optional<MeasurementByteCall> Call = getMeasurementByteCall(*CB, TLI);
    ASSERT_EQ(Call.has_value(), Want.has_value());
    if (!Call)
      continue;
    EXPECT_EQ(Call->Kind, *Want);
    EXPECT_EQ(Call->Length, Length);
    EXPECT_EQ(Call->Dest, Dest);
    bool Sets = *Want == Kind::Set || *Want == Kind::SetPattern;
    EXPECT_EQ(Call->Source, Sets ? nullptr : Source);
  }
}

unsigned countOpcode(const MeasurementByteLoop &Loop, unsigned Opcode) {
  unsigned N = 0;
  for (BasicBlock *BB : Loop.Blocks)
    for (Instruction &I : *BB)
      N += I.getOpcode() == Opcode;
  return N;
}

void expectSingleLoop(const MeasurementByteLoop &Loop) {
  ASSERT_NE(Loop.F, nullptr);
  ASSERT_FALSE(Loop.Blocks.empty());
  DominatorTree DT(*Loop.F);
  LoopInfo LI(DT);
  const llvm::Loop *L = LI.getLoopFor(Loop.Blocks.front());
  ASSERT_NE(L, nullptr);
  EXPECT_EQ(L->getNumBlocks(), Loop.Blocks.size());
  for (BasicBlock *BB : Loop.Blocks)
    EXPECT_TRUE(L->contains(BB));
}

class MeasurementByteLoopsTest : public testing::TestWithParam<const char *> {};

TEST_P(MeasurementByteLoopsTest, OneByteLoopPerKind) {
  LLVMContext Ctx;
  Module M("scratch", Ctx);
  M.setDataLayout(GetParam());
  Type *Patterns[] = {Type::getInt32Ty(Ctx), Type::getInt128Ty(Ctx),
                      FixedVectorType::get(Type::getInt16Ty(Ctx), 4)};
  Expected<MeasurementByteLoops> Loops = buildMeasurementByteLoops(M, Patterns);
  ASSERT_THAT_EXPECTED(Loops, Succeeded());
  ASSERT_EQ(Loops->SetPatterns.size(), std::size(Patterns));
  for (auto [Pattern, Entry] : zip_equal(Patterns, Loops->SetPatterns)) {
    auto &[Ty, Loop] = Entry;
    EXPECT_EQ(Ty, Pattern);
    expectSingleLoop(Loop);
    EXPECT_EQ(countOpcode(Loop, Instruction::Load), 0u);
    EXPECT_EQ(countOpcode(Loop, Instruction::Store), 1u);
    for (BasicBlock *BB : Loop.Blocks)
      for (Instruction &I : *BB)
        if (auto *Store = dyn_cast<StoreInst>(&I))
          EXPECT_EQ(Store->getValueOperand()->getType(), Pattern);
  }
  for (const MeasurementByteLoop *Loop :
       {&Loops->Copy, &Loops->MoveForward, &Loops->MoveBackward, &Loops->Set,
        &Loops->Compare})
    expectSingleLoop(*Loop);
  for (const MeasurementByteLoop *Loop :
       {&Loops->Copy, &Loops->MoveForward, &Loops->MoveBackward}) {
    EXPECT_EQ(countOpcode(*Loop, Instruction::Load), 1u);
    EXPECT_EQ(countOpcode(*Loop, Instruction::Store), 1u);
  }
  EXPECT_EQ(countOpcode(Loops->Set, Instruction::Load), 0u);
  EXPECT_EQ(countOpcode(Loops->Set, Instruction::Store), 1u);
  EXPECT_EQ(countOpcode(Loops->Compare, Instruction::Load), 2u);
  EXPECT_EQ(countOpcode(Loops->Compare, Instruction::Store), 0u);
  EXPECT_EQ(Loops->MoveForward.F, Loops->MoveBackward.F);
  for (BasicBlock *BB : Loops->MoveForward.Blocks)
    EXPECT_FALSE(is_contained(Loops->MoveBackward.Blocks, BB));
  EXPECT_FALSE(verifyModule(M, &errs()));
}

INSTANTIATE_TEST_SUITE_P(DataLayouts, MeasurementByteLoopsTest,
                         testing::Values("e-m:e-i64:64-n8:16:32:64-S128",
                                         "e-m:e-p:32:32-i64:64-n32-S128"));

} // namespace
