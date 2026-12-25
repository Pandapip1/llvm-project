; RUN: opt -module-summary %s -o %t.bc
; RUN: not llvm-measurement-solve %t.bc 2>&1 | FileCheck %s

; CHECK: reached function unpriced has no priced graph

@acc = thread_local global i64 0

define void @unpriced() {
  ret void
}

define void @root() #0 {
  call void @unpriced()
  ret void, !measurement.block_cost !0
}

attributes #0 = { "measurement-root"="acc" }

!0 = !{ptr @acc, i64 1}
