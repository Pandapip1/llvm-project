; RUN: opt -passes=loop-rotate -S %s | FileCheck %s

declare void @visit(i64)

define i64 @rotate(i64 %s, i64 %n) {
; CHECK-LABEL: define i64 @rotate(
; CHECK: add i64 %s, 7, !llvm.measurement ![[BOTH:[0-9]+]]
; CHECK: add i64 {{.*}}, 7, !llvm.measurement ![[BOTH]]
entry:
  br label %header
header:
  %i = phi i64 [ %s, %entry ], [ %next, %body ]
  %t = add i64 %i, 7, !llvm.measurement !0
  %c = icmp slt i64 %t, %n
  br i1 %c, label %body, label %exit
body:
  call void @visit(i64 %i)
  %next = add i64 %i, 1
  br label %header
exit:
  %r = phi i64 [ %i, %header ]
  ret i64 %r
}

!0 = !{!1, !2}
!1 = !{i128 1, i128 10, !3, !4}
!2 = !{i128 1, i128 11, !3, !4}
!3 = !{}
!4 = !{!3}

; CHECK-DAG: ![[OUTER:[0-9]+]] = !{i128 1, i128 10, ![[CTX:[0-9]+]], ![[SET:[0-9]+]]}
; CHECK-DAG: ![[INNER:[0-9]+]] = !{i128 1, i128 11, ![[CTX]], ![[SET]]}
; CHECK-DAG: ![[BOTH]] = !{![[OUTER]], ![[INNER]]}
