; RUN: not opt -passes=verify -disable-output %s 2>&1 | FileCheck %s

define void @invalid(ptr %p) {
; CHECK: expected a non-empty measurement tuple
  store i8 1, ptr %p, !llvm.measurement !0
; CHECK: expected a measurement record
  store i8 2, ptr %p, !llvm.measurement !1
; CHECK: expected a measurement record
  store i8 3, ptr %p, !llvm.measurement !2
; CHECK: duplicate measurement record
  store i8 4, ptr %p, !llvm.measurement !3
  ret void
}

!0 = !{}
!1 = !{i128 17}
!2 = distinct !{!2}
!3 = !{!4, !4}
!4 = !{i128 37}
