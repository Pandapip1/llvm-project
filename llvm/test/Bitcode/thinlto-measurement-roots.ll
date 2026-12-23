; RUN: opt -module-summary %s -o %t.bc
; RUN: llvm-dis %t.bc -o - | FileCheck %s
; RUN: llvm-bcanalyzer -dump %t.bc | FileCheck %s --check-prefix=BC
; RUN: llvm-dis %t.bc -o %t.ll
; RUN: llvm-as %t.ll -o - | llvm-dis -o - | FileCheck %s
; RUN: llvm-lto -thinlto-action=thinlink -o %t.index.bc %t.bc
; RUN: llvm-dis %t.index.bc -o - | FileCheck %s --check-prefix=COMBINED

target datalayout = "e-m:e-p270:32:32-p271:32:32-p272:64:64-i64:64-i128:128-f80:128-n8:16:32:64-S128"
target triple = "x86_64-unknown-linux-gnu"

@first = thread_local global i64 0
@second = thread_local global i64 0

define void @one_root() "measurement-root"="first" {
  ret void
}

define void @two_roots() "measurement-root"="first,second" {
  ret void
}

define void @not_a_root() {
  ret void
}

; CHECK-DAG: (name: "one_root", summaries: (function: ({{.*}}, measurementRoots: ([[FIRST:[0-9]+]]))
; CHECK-DAG: (name: "two_roots", summaries: (function: ({{.*}}, measurementRoots: ([[FIRST]], [[SECOND:[0-9]+]]))
; CHECK-DAG: (name: "not_a_root", summaries: (function: ({{.*}}, insts: 1, signature: (function: {{[0-9]+}})))) ;

; BC: <MEASUREMENT_ROOTS

; COMBINED-DAG: measurementRoots: ({{[0-9]+}})
; COMBINED-DAG: measurementRoots: ({{[0-9]+}}, {{[0-9]+}})
