; RUN: opt -passes=always-inline -S %s | FileCheck %s

define internal i32 @callee(i32 %x) alwaysinline {
  %y = add i32 %x, 2, !llvm.measurement !0
  ret i32 %y
}

define i32 @caller(i32 %x) {
; CHECK-LABEL: define i32 @caller(
; CHECK: add i32 %x, 2, !llvm.measurement ![[ALL:[0-9]+]]
  %y = call i32 @callee(i32 %x), !llvm.measurement !4
  ret i32 %y
}

!0 = !{!1, !2}
!1 = !{i128 1, i128 11, !5, !6}
!2 = !{i128 1, i128 12, !5, !6}
!3 = !{i128 1, i128 10, !5, !6}
!4 = !{!3}
!5 = !{}
!6 = !{!5}

; CHECK-DAG: ![[OUTER:[0-9]+]] = !{i128 1, i128 10, ![[CTX:[0-9]+]], ![[SET:[0-9]+]]}
; CHECK-DAG: ![[MIDDLE:[0-9]+]] = !{i128 1, i128 11, ![[CTX]], ![[SET]]}
; CHECK-DAG: ![[INNER:[0-9]+]] = !{i128 1, i128 12, ![[CTX]], ![[SET]]}
; CHECK-DAG: ![[ALL]] = !{![[MIDDLE]], ![[INNER]], ![[OUTER]]}
