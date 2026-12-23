; RUN: not opt -passes=measurement-placement -disable-output %s 2>&1 | FileCheck %s

@narrow = global i32 0, align 4
@acc = global i64 0, align 8

; CHECK: error: {{.*}}!measurement.block_cost must be !{ptr <64-bit accumulator>, i64 <cost>, ...} with each accumulator at most once
define void @narrow_accumulator() {
  ret void, !measurement.block_cost !0
}

; CHECK: error: {{.*}}!measurement.block_cost must be !{ptr <64-bit accumulator>, i64 <cost>, ...} with each accumulator at most once
define void @narrow_cost() {
  ret void, !measurement.block_cost !1
}

; CHECK: error: {{.*}}!measurement.block_cost must be !{ptr <64-bit accumulator>, i64 <cost>, ...} with each accumulator at most once
define void @odd_operands() {
  ret void, !measurement.block_cost !2
}

; CHECK: error: {{.*}}!measurement.block_cost must be !{ptr <64-bit accumulator>, i64 <cost>, ...} with each accumulator at most once
define void @repeated_accumulator() {
  ret void, !measurement.block_cost !3
}

!0 = !{ptr @narrow, i64 1}
!1 = !{ptr @acc, i32 1}
!2 = !{ptr @acc, i64 1, ptr @acc}
!3 = !{ptr @acc, i64 1, ptr @acc, i64 2}
