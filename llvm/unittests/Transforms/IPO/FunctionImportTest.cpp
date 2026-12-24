//===- FunctionImportTest.cpp - Unit tests for FunctionImport -------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "llvm/Transforms/IPO/FunctionImport.h"
#include "llvm/Analysis/ModuleSummaryAnalysis.h"
#include "llvm/Analysis/ProfileSummaryInfo.h"
#include "llvm/AsmParser/Parser.h"
#include "llvm/IR/LLVMContext.h"
#include "llvm/IR/Module.h"
#include "llvm/Support/SourceMgr.h"
#include "llvm/Transforms/Utils/AssignGUID.h"
#include "gtest/gtest.h"

using namespace llvm;

static const char HelperIR[] = R"(
define i32 @helper() {
  ret i32 2
}
)";

static const char UserIR[] = R"(
define i32 @user() {
  %r = call i32 @helper()
  ret i32 %r
}

declare i32 @helper()
)";

static std::unique_ptr<Module> parse(LLVMContext &C, StringRef Name,
                                     StringRef IR) {
  SMDiagnostic Err;
  std::unique_ptr<Module> M = parseAssemblyString(IR, Err, C);
  if (!M)
    Err.print("FunctionImportTest", errs());
  M->setModuleIdentifier(Name);
  AssignGUIDPass::runOnModule(*M);
  return M;
}

static bool helperNotEligibleToImport(bool PreOptimized) {
  LLVMContext C;
  std::unique_ptr<Module> M = parse(C, "helper", HelperIR);
  if (PreOptimized)
    M->setPreOptimized();
  ProfileSummaryInfo PSI(*M);
  ModuleSummaryIndex Index = buildModuleSummaryIndex(*M, nullptr, &PSI);
  ValueInfo VI = Index.getValueInfo(M->getFunction("helper")->getGUID());
  return VI.getSummaryList().front()->notEligibleToImport();
}

static bool importsHelper(bool PreOptimized) {
  LLVMContext C;
  std::unique_ptr<Module> Helper = parse(C, "helper", HelperIR);
  std::unique_ptr<Module> User = parse(C, "user", UserIR);
  if (PreOptimized)
    User->setPreOptimized();
  ProfileSummaryInfo PSI(*Helper);
  ModuleSummaryIndex Index = buildModuleSummaryIndex(*Helper, nullptr, &PSI);
  FunctionImporter::ImportIDTable IDs;
  FunctionImporter::ImportMapTy ImportList(IDs);
  ImportList.addDefinition("helper", Helper->getFunction("helper")->getGUID());
  FunctionImporter Importer(
      Index,
      [&](StringRef) -> Expected<std::unique_ptr<Module>> {
        return std::move(Helper);
      },
      /*ClearDSOLocalOnDeclarations=*/false);
  cantFail(Importer.importFunctions(*User, ImportList));
  return !User->getFunction("helper")->isDeclaration();
}

TEST(FunctionImportTest, PreOptimizedModuleIsNotImportedFrom) {
  EXPECT_FALSE(helperNotEligibleToImport(/*PreOptimized=*/false));
  EXPECT_TRUE(helperNotEligibleToImport(/*PreOptimized=*/true));
}

TEST(FunctionImportTest, PreOptimizedModuleIsNotImportedInto) {
  EXPECT_TRUE(importsHelper(/*PreOptimized=*/false));
  EXPECT_FALSE(importsHelper(/*PreOptimized=*/true));
}
