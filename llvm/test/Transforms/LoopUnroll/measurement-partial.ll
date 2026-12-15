; RUN: opt -passes=loop-unroll -S %s | FileCheck %s

declare void @visit(i64)

define void @partial() {
; CHECK-LABEL: define void @partial(
; CHECK: call void @visit(i64 {{.*}}), !llvm.measurement ![[R0:[0-9]+]]
; CHECK: call void @visit(i64 {{.*}}), !llvm.measurement ![[R1:[0-9]+]]
; CHECK-NOT: call void @visit
; CHECK: ret void
entry:
  br label %body
body:
  %iv = phi i64 [ 0, %entry ], [ %next, %body ]
  call void @visit(i64 %iv), !llvm.measurement !0
  %next = add nuw nsw i64 %iv, 1
  %more = icmp ult i64 %next, 32
  br i1 %more, label %body, label %exit, !llvm.loop !10
exit:
  ret void
}

!0 = !{!1}
!1 = !{i128 1, i128 2, !2, !3}
!2 = !{}
!3 = !{!4}
!4 = !{!5}
!5 = !{i128 12, !6}
!6 = !{i8 2, !7, !8}
!7 = distinct !{i8 0}
!8 = !{i8 1, i32 5}
!10 = distinct !{!10, !11, !12}
!11 = !{!"llvm.loop.measurement", i128 12, !7}
!12 = !{!"llvm.loop.unroll.count", i32 2}

; CHECK: ![[R0]] = !{![[REC0:[0-9]+]]}
; CHECK: ![[REC0]] = !{i128 1, i128 2, ![[CTX:[0-9]+]], ![[SET0:[0-9]+]]}
; CHECK: ![[SET0]] = !{![[PT0:[0-9]+]]}
; CHECK: ![[PT0]] = !{![[AXIS0:[0-9]+]]}
; CHECK: ![[AXIS0]] = !{i128 12, ![[SUM0:[0-9]+]]}
; CHECK: ![[SUM0]] = !{i8 2, ![[EXPR0:[0-9]+]], ![[FIVE:[0-9]+]]}
; CHECK: ![[EXPR0]] = !{i8 2, ![[MULT:[0-9]+]], ![[ZERO:[0-9]+]]}
; CHECK: ![[MULT]] = !{i8 3, ![[ORD:[0-9]+]], ![[TWO:[0-9]+]]}
; CHECK: ![[ORD]] = distinct !{i8 0}
; CHECK: ![[TWO]] = !{i8 1, i32 2}
; CHECK: ![[ZERO]] = !{i8 1, i32 0}
; CHECK: ![[FIVE]] = !{i8 1, i32 5}
; CHECK: ![[R1]] = !{![[REC1:[0-9]+]]}
; CHECK: ![[REC1]] = !{i128 1, i128 2, ![[CTX]], ![[SET1:[0-9]+]]}
; CHECK: ![[SET1]] = !{![[PT1:[0-9]+]]}
; CHECK: ![[PT1]] = !{![[AXIS1:[0-9]+]]}
; CHECK: ![[AXIS1]] = !{i128 12, ![[SUM1:[0-9]+]]}
; CHECK: ![[SUM1]] = !{i8 2, ![[EXPR1:[0-9]+]], ![[FIVE]]}
; CHECK: ![[EXPR1]] = !{i8 2, ![[MULT]], ![[ONE:[0-9]+]]}
; CHECK: ![[ONE]] = !{i8 1, i32 1}
