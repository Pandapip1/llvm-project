//===- llvm-measurement-solve.cpp - Solve priced-graph summaries ----------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Combines the summaries of the given bitcode files and prints the solve of
// their priced graphs: the least iteration cost of each --region, the
// external calls on its minimizing iteration, and the roots reaching each
// function.
//
//===----------------------------------------------------------------------===//

#include "llvm/ADT/APInt.h"
#include "llvm/Bitcode/BitcodeReader.h"
#include "llvm/IR/ModuleSummaryIndex.h"
#include "llvm/Support/CommandLine.h"
#include "llvm/Support/Error.h"
#include "llvm/Support/InitLLVM.h"
#include "llvm/Support/MemoryBuffer.h"
#include "llvm/Support/raw_ostream.h"
#include "llvm/Transforms/Instrumentation/MeasurementSolve.h"

using namespace llvm;

static cl::list<std::string> InputFilenames(cl::Positional, cl::OneOrMore,
                                            cl::desc("<summary bitcode files>"));

static cl::list<std::string>
    Regions("region", cl::desc("<accumulator>:<region id>, a named region"));

static cl::list<std::string>
    Exported("export", cl::desc("A function callable from outside"));

static constexpr unsigned IdBits = 128;
static constexpr unsigned WordBits = 64;
static constexpr unsigned Decimal = 10;

static ExitOnError ExitOnErr;

int main(int argc, char **argv) {
  InitLLVM X(argc, argv);
  ExitOnErr.setBanner(std::string(argv[0]) + ": ");
  cl::ParseCommandLineOptions(argc, argv, "measurement graph solve\n");

  ModuleSummaryIndex Index(/*HaveGVs=*/false);
  std::vector<std::unique_ptr<MemoryBuffer>> Buffers;
  for (const std::string &Filename : InputFilenames) {
    Buffers.push_back(
        ExitOnErr(errorOrToExpected(MemoryBuffer::getFile(Filename))));
    ExitOnErr(readModuleSummaryIndex(*Buffers.back(), Index));
  }

  SmallVector<MeasurementNamedRegion, 1> Named;
  SmallVector<std::pair<StringRef, StringRef>, 1> Names;
  for (StringRef Region : Regions) {
    auto [Accumulator, Id] = Region.split(':');
    APInt Value;
    if (Accumulator.empty() || Id.getAsInteger(Decimal, Value) ||
        Value.getActiveBits() > IdBits)
      ExitOnErr(createStringError("malformed --region " + Region));
    Value = Value.zextOrTrunc(IdBits);
    Named.push_back(
        {GlobalValue::getGUIDAssumingExternalLinkage(Accumulator),
         {Value.extractBitsAsZExtValue(WordBits, WordBits),
          Value.extractBitsAsZExtValue(WordBits, 0)}});
    Names.push_back({Accumulator, Id});
  }
  SmallVector<GlobalValue::GUID, 0> Exports;
  for (StringRef Name : Exported)
    Exports.push_back(GlobalValue::getGUIDAssumingExternalLinkage(Name));

  MeasurementSolution Solution =
      ExitOnErr(solveMeasurement(Index, Named, Exports));

  auto Name = [&](GlobalValue::GUID GUID) -> std::string {
    if (ValueInfo VI = Index.getValueInfo(GUID); VI && !VI.name().empty())
      return VI.name().str();
    return std::to_string(GUID);
  };
  for (auto [Min, N] : zip_equal(Solution.MinIteration, Names)) {
    outs() << "min_iteration " << N.first << " " << N.second << " = ";
    if (Min)
      outs() << *Min << "\n";
    else
      outs() << "none\n";
  }
  for (const MeasurementExternalCall &Call : Solution.External) {
    auto [Accumulator, Id] = Names[Call.Named];
    outs() << "external " << Accumulator << " " << Id << " ";
    if (Call.Kind == MeasurementExternalCall::Callee)
      outs() << "callee " << Name(Call.Function) << " " << Name(Call.Target);
    else
      outs() << "indirect " << Name(Call.Function) << " " << Call.Target;
    outs() << "\n";
  }
  for (auto [Function, Root] : Solution.Reach)
    outs() << "reach " << Name(Function) << " " << Name(Root) << "\n";
  return 0;
}
