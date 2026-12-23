; RUN: not opt -passes=measurement-placement -disable-output %s 2>&1 | FileCheck %s

@acc = thread_local global i64 0

declare ptr @malloc(i64)

; CHECK: error: !measurement.byte_cost is only valid on memcpy, memmove, memset, memset.pattern, memcmp and bcmp calls
define void @not_a_copy(i64 %n) {
  %p = call ptr @malloc(i64 %n), !measurement.byte_cost !0
  ret void
}

; CHECK: error: !measurement.byte_cost must be !{ptr <64-bit accumulator>, i64 <cost>, ...} with each accumulator at most once
define void @odd(ptr %d, ptr %s, i64 %n) {
  call void @llvm.memcpy.p0.p0.i64(ptr %d, ptr %s, i64 %n, i1 false), !measurement.byte_cost !1
  ret void
}

; CHECK: error: !measurement.byte_cost must be !{ptr <64-bit accumulator>, i64 <forward cost>, i64 <backward cost>, ...} with each accumulator at most once
define void @move_one_cost(ptr %d, ptr %s, i64 %n) {
  call void @llvm.memmove.p0.p0.i64(ptr %d, ptr %s, i64 %n, i1 false), !measurement.byte_cost !2
  ret void
}

declare void @llvm.memcpy.p0.p0.i64(ptr, ptr, i64, i1)
declare void @llvm.memmove.p0.p0.i64(ptr, ptr, i64, i1)

!0 = !{ptr @acc, i64 1}
!1 = !{ptr @acc}
!2 = !{ptr @acc, i64 1}
