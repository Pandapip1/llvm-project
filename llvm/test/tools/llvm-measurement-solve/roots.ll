; RUN: opt -module-summary %s -o %t.bc
; RUN: llvm-measurement-solve %t.bc | FileCheck %s

; CHECK-DAG: reach r1 r1
; CHECK-DAG: reach r2 r2
; CHECK-DAG: reach c1 r1
; CHECK-DAG: reach c1 r2
; CHECK-DAG: reach c2 r1
; CHECK-DAG: reach c3 r2
; CHECK-NOT: reach c2 r2
; CHECK-NOT: reach c3 r1

@acc = thread_local global i64 0
@table = global [1 x ptr] [ptr @c3]

define void @c1() {
  ret void, !measurement.block_cost !0
}

define void @c2() {
  ret void, !measurement.block_cost !0
}

define void @c3() {
  ret void, !measurement.block_cost !0
}

define void @r1() #0 {
  call void @c1()
  call void @c2()
  ret void, !measurement.block_cost !0
}

define void @r2(ptr %p) #0 {
  call void @c1()
  call void %p()
  ret void, !measurement.block_cost !0
}

attributes #0 = { "measurement-root"="acc" }

!0 = !{ptr @acc, i64 1}
