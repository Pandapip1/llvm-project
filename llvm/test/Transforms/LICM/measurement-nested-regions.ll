; RUN: opt -passes='loop-mssa(licm)' -S %s | FileCheck %s

define i64 @hoist(i64 %a, i64 %b, i64 %n) {
; CHECK-LABEL: define i64 @hoist(
; CHECK: entry:
; CHECK: %inv = add i64 %a, %b, !llvm.measurement ![[BOTH:[0-9]+]]
; CHECK: body:
; CHECK-NOT: %inv = add
entry:
  br label %body
body:
  %i = phi i64 [ 0, %entry ], [ %next, %body ]
  %acc = phi i64 [ 0, %entry ], [ %acc.next, %body ]
  %inv = add i64 %a, %b, !llvm.measurement !0
  %acc.next = add i64 %acc, %inv
  %next = add i64 %i, 1
  %more = icmp ult i64 %next, %n
  br i1 %more, label %body, label %exit
exit:
  %r = phi i64 [ %acc.next, %body ]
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
