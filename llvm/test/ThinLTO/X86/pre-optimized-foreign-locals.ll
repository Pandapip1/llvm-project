; A module that imported code referencing another module's locals keeps their
; GUIDs on the promoted declarations. When it enters a later link as a
; pre-optimized module, that link exports the locals, so they are promoted
; under the names the pre-optimized module references.
; RUN: rm -rf %t && split-file %s %t && cd %t
; RUN: opt -module-summary a.ll -o a.bc
; RUN: opt -module-summary b.ll -o b.bc

;; First link: b imports @f, which references a's locals @counter and @bump.
;; @bump is over the import limit and stays in a, so both are promoted.
; RUN: llvm-lto2 run a.bc b.bc -o stage -save-temps -import-instr-limit=4 \
; RUN:     -r=a.bc,f,plx \
; RUN:     -r=b.bc,g,plx \
; RUN:     -r=b.bc,f,
; RUN: llvm-dis stage.2.5.precodegen.bc -o - | FileCheck %s --check-prefix=STAGE

;; Second link: b's optimized module enters pre-optimized.
; RUN: llvm-link stage.2.5.precodegen.bc flag.ll -o frozen.bc
; RUN: opt -module-summary frozen.bc -o c.bc
; RUN: llvm-lto -thinlto-action=run a.bc c.bc -exported-symbol=g
; RUN: llvm-nm c.bc.thinlto.o a.bc.thinlto.o | FileCheck %s --check-prefix=NM

; STAGE-DAG: @counter.llvm.{{[0-9]+}} = external hidden local_unnamed_addr global i32, !guid
; STAGE-DAG: declare !guid !{{[0-9]+}} hidden void @bump.llvm.{{[0-9]+}}()

; NM-LABEL: c.bc.thinlto.o:
; NM-DAG: U [[BUMP:bump\.llvm\.[0-9]+]]
; NM-DAG: U [[COUNTER:counter\.llvm\.[0-9]+]]
; NM-LABEL: a.bc.thinlto.o:
; NM-DAG: T [[BUMP]]
; NM-DAG: {{[BD]}} [[COUNTER]]

;--- a.ll
source_filename = "a.c"
target datalayout = "e-m:e-p270:32:32-p271:32:32-p272:64:64-i64:64-i128:128-f80:128-n8:16:32:64-S128"
target triple = "x86_64-unknown-linux-gnu"

@counter = internal global i32 0

define void @f() {
  call void @bump()
  store i32 1, ptr @counter
  ret void
}

define internal void @bump() noinline {
  %v = load i32, ptr @counter
  %a = mul i32 %v, 3
  %b = xor i32 %a, 5
  %c = add i32 %b, 7
  store i32 %c, ptr @counter
  ret void
}

;--- b.ll
source_filename = "b.c"
target datalayout = "e-m:e-p270:32:32-p271:32:32-p272:64:64-i64:64-i128:128-f80:128-n8:16:32:64-S128"
target triple = "x86_64-unknown-linux-gnu"

define void @g() {
  call void @f()
  ret void
}

declare void @f()

;--- flag.ll
target datalayout = "e-m:e-p270:32:32-p271:32:32-p272:64:64-i64:64-i128:128-f80:128-n8:16:32:64-S128"
target triple = "x86_64-unknown-linux-gnu"

!llvm.module.flags = !{!0}
!0 = !{i32 7, !"pre-optimized", i32 1}
