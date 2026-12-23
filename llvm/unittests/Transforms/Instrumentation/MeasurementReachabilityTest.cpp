//===- MeasurementReachabilityTest.cpp ------------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "llvm/Transforms/Instrumentation/MeasurementReachability.h"
#include "llvm/Analysis/ModuleSummaryAnalysis.h"
#include "llvm/Analysis/ProfileSummaryInfo.h"
#include "llvm/AsmParser/Parser.h"
#include "llvm/IR/LLVMContext.h"
#include "llvm/IR/Module.h"
#include "llvm/IR/ModuleSummaryIndex.h"
#include "llvm/Support/SourceMgr.h"
#include "llvm/Transforms/Utils/AssignGUID.h"
#include "gtest/gtest.h"

using namespace llvm;

namespace {

constexpr char Program[] = R"IR(
@vtable = constant { ptr, ptr } { ptr @drop_in_place, ptr @method }
@fn_slot = global ptr @fn_target
@closure_slot = global ptr @closure_body
@other_slot = global ptr @other_type

declare void @outside()

define void @dyn_root(ptr %self, ptr %vtable) "measurement-root"="acc.dyn_root" {
  %slot = getelementptr inbounds i8, ptr %vtable, i64 8
  %method = load ptr, ptr %slot
  call void %method(ptr %self)
  ret void
}

define i32 @fn_pointer_root(ptr %f) "measurement-root"="acc.fn_pointer_root" {
  %r = call i32 %f(i32 1)
  ret i32 %r
}

define i64 @closure_root(ptr %f) "measurement-root"="acc.closure_root" {
  %r = call i64 %f(i64 2)
  ret i64 %r
}

define void @outside_root() "measurement-root"="acc.outside_root" {
  call void @outside()
  ret void
}

define void @drop_in_place(ptr %self) {
  ret void
}

define void @method(ptr %self) {
  call void @helper()
  ret void
}

define void @helper() {
  ret void
}

define i32 @fn_target(i32 %x) {
  ret i32 %x
}

define i64 @closure_body(i64 %x) {
  ret i64 %x
}

define float @other_type(float %x) {
  ret float %x
}

define void @not_address_taken(ptr %self) {
  ret void
}

define void @exported() {
  ret void
}

define void @shared_root() "measurement-root"="acc.first,acc.second" {
  call void @helper()
  ret void
}
)IR";

class MeasurementReachabilityTest : public testing::Test {
protected:
  void SetUp() override {
    SMDiagnostic Err;
    M = parseAssemblyString(Program, Err, Context);
    ASSERT_TRUE(M) << Err.getMessage();
    AssignGUIDPass::runOnModule(*M);
    ProfileSummaryInfo PSI(*M);
    Index = std::make_unique<ModuleSummaryIndex>(
        buildModuleSummaryIndex(*M, nullptr, &PSI));
  }

  GlobalValue::GUID guid(StringRef Name) {
    return M->getNamedValue(Name)->getGUID();
  }

  DenseSet<GlobalValue::GUID> reach(StringRef Root) {
    return computeMeasurementReachable(
        *Index, GlobalValue::getGUIDAssumingExternalLinkage(("acc." + Root).str()),
        {guid("exported")});
  }

  LLVMContext Context;
  std::unique_ptr<Module> M;
  std::unique_ptr<ModuleSummaryIndex> Index;
};

TEST_F(MeasurementReachabilityTest, DynCallReachesMethodsOfItsType) {
  auto Reached = reach("dyn_root");
  EXPECT_TRUE(Reached.contains(guid("method")));
  EXPECT_TRUE(Reached.contains(guid("drop_in_place")));
  EXPECT_TRUE(Reached.contains(guid("helper")));
  EXPECT_FALSE(Reached.contains(guid("not_address_taken")));
  EXPECT_FALSE(Reached.contains(guid("fn_target")));
  EXPECT_FALSE(Reached.contains(guid("other_type")));
  EXPECT_FALSE(Reached.contains(guid("exported")));
}

TEST_F(MeasurementReachabilityTest, FnPointerReachesItsTarget) {
  auto Reached = reach("fn_pointer_root");
  EXPECT_TRUE(Reached.contains(guid("fn_target")));
  EXPECT_FALSE(Reached.contains(guid("closure_body")));
  EXPECT_FALSE(Reached.contains(guid("other_type")));
  EXPECT_FALSE(Reached.contains(guid("method")));
}

TEST_F(MeasurementReachabilityTest, ClosureReachesItsBody) {
  auto Reached = reach("closure_root");
  EXPECT_TRUE(Reached.contains(guid("closure_body")));
  EXPECT_FALSE(Reached.contains(guid("fn_target")));
  EXPECT_FALSE(Reached.contains(guid("other_type")));
}

TEST_F(MeasurementReachabilityTest, OutsideCallReachesAddressTakenAndExported) {
  auto Reached = reach("outside_root");
  for (StringRef Name : {"method", "drop_in_place", "helper", "fn_target",
                         "closure_body", "other_type", "exported"})
    EXPECT_TRUE(Reached.contains(guid(Name))) << Name;
  EXPECT_FALSE(Reached.contains(guid("not_address_taken")));
}

TEST_F(MeasurementReachabilityTest, RootsBelongToTheirAccumulators) {
  auto Reached = reach("dyn_root");
  EXPECT_TRUE(Reached.contains(guid("dyn_root")));
  for (StringRef Name : {"fn_pointer_root", "closure_root", "outside_root",
                         "shared_root"})
    EXPECT_FALSE(Reached.contains(guid(Name))) << Name;
}

TEST_F(MeasurementReachabilityTest, OneRootServesEveryListedAccumulator) {
  for (StringRef Accumulator : {"first", "second"}) {
    auto Reached = reach(Accumulator);
    EXPECT_TRUE(Reached.contains(guid("shared_root"))) << Accumulator;
    EXPECT_TRUE(Reached.contains(guid("helper"))) << Accumulator;
    EXPECT_FALSE(Reached.contains(guid("dyn_root"))) << Accumulator;
  }
}

TEST_F(MeasurementReachabilityTest, MissingSignatureMatchesEveryCall) {
  SMDiagnostic Err;
  auto Unsigned = parseSummaryIndexAssemblyString(R"(
^0 = module: (path: "unsigned.o", hash: (0, 0, 0, 0, 0))
^1 = gv: (name: "root", summaries: (function: (module: ^0, flags: (linkage: external, visibility: default, notEligibleToImport: 0, live: 0, dsoLocal: 0, importType: definition, noRenameOnPromotion: 0), insts: 1, signature: (function: 1, indirectCalls: (2)), measurementRoots: (7))))
^2 = gv: (name: "unknown", summaries: (function: (module: ^0, flags: (linkage: external, visibility: default, notEligibleToImport: 0, live: 0, dsoLocal: 0, importType: definition, noRenameOnPromotion: 0), insts: 1)))
^3 = gv: (name: "typed", summaries: (function: (module: ^0, flags: (linkage: external, visibility: default, notEligibleToImport: 0, live: 0, dsoLocal: 0, importType: definition, noRenameOnPromotion: 0), insts: 1, signature: (function: 3))))
^4 = gv: (name: "slots", summaries: (variable: (module: ^0, flags: (linkage: external, visibility: default, notEligibleToImport: 0, live: 0, dsoLocal: 0, importType: definition, noRenameOnPromotion: 0), varFlags: (readonly: 0), refs: (^2, ^3))))
)",
                                                  Err);
  ASSERT_TRUE(Unsigned) << Err.getMessage();
  auto Reached = computeMeasurementReachable(
      *Unsigned, 7, {});
  EXPECT_TRUE(
      Reached.contains(GlobalValue::getGUIDAssumingExternalLinkage("unknown")));
  EXPECT_FALSE(
      Reached.contains(GlobalValue::getGUIDAssumingExternalLinkage("typed")));
}

} // namespace
