; RUN: opt -passes=loop-unroll -S %s | FileCheck %s

declare void @visit(i64)

define void @unroll() {
; CHECK-LABEL: define void @unroll(
; CHECK: call void @visit(i64 0), !llvm.measurement ![[C0:[0-9]+]]
; CHECK: call void @visit(i64 1), !llvm.measurement ![[C1:[0-9]+]]
; CHECK-NOT: call void @visit
; CHECK: ret void
entry:
  br label %body
body:
  %iv = phi i64 [ 0, %entry ], [ %next, %body ]
  call void @visit(i64 %iv), !llvm.measurement !0
  %next = add nuw nsw i64 %iv, 1
  %more = icmp ult i64 %next, 2
  br i1 %more, label %body, label %exit, !llvm.loop !8
exit:
  ret void
}

!0 = !{!1, !2}
!1 = !{i128 1, i128 10, !3, !4}
!2 = !{i128 1, i128 11, !3, !5}
!3 = !{}
!4 = !{!3}
!5 = !{!6}
!6 = !{!7}
!7 = !{i128 12, !11}
!8 = distinct !{!8, !9, !10}
!9 = !{!"llvm.loop.measurement", i128 12, !11}
!10 = !{!"llvm.loop.unroll.full"}
!11 = distinct !{i8 0}

; CHECK-DAG: ![[OUTER:[0-9]+]] = !{i128 1, i128 10, ![[CTX:[0-9]+]], ![[OUTERSET:[0-9]+]]}
; CHECK-DAG: ![[OUTERSET]] = !{![[CTX]]}
; CHECK-DAG: ![[INNER0:[0-9]+]] = !{i128 1, i128 11, ![[CTX]], ![[SET0:[0-9]+]]}
; CHECK-DAG: ![[SET0]] = !{![[POINT0:[0-9]+]]}
; CHECK-DAG: ![[POINT0]] = !{![[AXIS0:[0-9]+]]}
; CHECK-DAG: ![[AXIS0]] = !{i128 12, ![[ZERO:[0-9]+]]}
; CHECK-DAG: ![[ZERO]] = !{i8 1, i32 0}
; CHECK-DAG: ![[INNER1:[0-9]+]] = !{i128 1, i128 11, ![[CTX]], ![[SET1:[0-9]+]]}
; CHECK-DAG: ![[SET1]] = !{![[POINT1:[0-9]+]]}
; CHECK-DAG: ![[POINT1]] = !{![[AXIS1:[0-9]+]]}
; CHECK-DAG: ![[AXIS1]] = !{i128 12, ![[ONE:[0-9]+]]}
; CHECK-DAG: ![[ONE]] = !{i8 1, i32 1}
; CHECK-DAG: ![[C0]] = !{![[OUTER]], ![[INNER0]]}
; CHECK-DAG: ![[C1]] = !{![[OUTER]], ![[INNER1]]}
