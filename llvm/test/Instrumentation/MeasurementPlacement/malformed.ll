; RUN: not opt -passes=measurement-placement -disable-output %s 2>&1 | FileCheck %s

@narrow = global i32 0, align 4
@acc = global i64 0, align 8

; CHECK: error: {{.*}}!measurement.block_cost must be !{ptr <64-bit accumulator>, i64 <cost>}
define void @narrow_accumulator() {
  ret void, !measurement.block_cost !0
}

; CHECK: error: {{.*}}!measurement.block_cost must be !{ptr <64-bit accumulator>, i64 <cost>}
define void @narrow_cost() {
  ret void, !measurement.block_cost !1
}

!0 = !{ptr @narrow, i64 1}
!1 = !{ptr @acc, i32 1}
