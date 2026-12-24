; A module with the "pre-optimized" flag is neither imported from nor imported
; into, and the ThinLTO backend does not optimize it again.
; RUN: opt -module-summary %s -o %t1.bc
; RUN: opt -module-summary %p/Inputs/pre-optimized.ll -o %t2.bc
; RUN: llvm-dis %t2.bc -o - | FileCheck %s --check-prefix=SUMMARY

; RUN: llvm-lto2 run %t1.bc %t2.bc -o %t.o -save-temps \
; RUN:     -r=%t1.bc,main,plx \
; RUN:     -r=%t1.bc,helper,plx \
; RUN:     -r=%t1.bc,frozen,l \
; RUN:     -r=%t2.bc,frozen,plx \
; RUN:     -r=%t2.bc,helper,l
; RUN: llvm-dis %t.o.1.3.import.bc -o - | FileCheck %s --check-prefix=USER
; RUN: llvm-dis %t.o.2.3.import.bc -o - | FileCheck %s --check-prefix=FROZEN
; RUN: llvm-dis %t.o.2.5.precodegen.bc -o - | FileCheck %s --check-prefix=FROZEN

; SUMMARY: gv: (name: "frozen", summaries: (function: (module: ^0, flags: ({{.*}}notEligibleToImport: 1

; USER: declare i32 @frozen()

; FROZEN: define dso_local i32 @frozen()
; FROZEN-NEXT: %a = add i32 1, 1
; FROZEN: declare i32 @helper()

target datalayout = "e-m:e-p270:32:32-p271:32:32-p272:64:64-i64:64-i128:128-f80:128-n8:16:32:64-S128"
target triple = "x86_64-unknown-linux-gnu"

define i32 @main() {
  %r = call i32 @frozen()
  ret i32 %r
}

define i32 @helper() {
  ret i32 2
}

declare i32 @frozen()
