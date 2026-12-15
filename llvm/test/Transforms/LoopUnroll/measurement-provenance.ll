; RUN: opt -passes=loop-unroll -S %s | FileCheck %s

declare void @visit(i64)

define void @unroll() {
; CHECK-LABEL: define void @unroll(
; CHECK: call void @visit(i64 0), !llvm.measurement ![[R0:[0-9]+]], !llvm.measurement.callsite ![[S0:[0-9]+]]
; CHECK: call void @visit(i64 1), !llvm.measurement ![[R1:[0-9]+]], !llvm.measurement.callsite ![[S1:[0-9]+]]
; CHECK-NOT: call void @visit
; CHECK: ret void
entry:
  br label %body
body:
  %iv = phi i64 [ 0, %entry ], [ %next, %body ]
  call void @visit(i64 %iv), !llvm.measurement !0, !llvm.measurement.callsite !7
  %next = add nuw nsw i64 %iv, 1
  %more = icmp ult i64 %next, 2
  br i1 %more, label %body, label %exit, !llvm.loop !11
exit:
  ret void
}

!0 = !{!1}
!1 = !{i128 1, i128 2, !2, !3}
!2 = !{}
!3 = !{!4}
!4 = !{!5, !6}
!5 = !{i128 12, !14}
!6 = !{i128 12, !15}
!7 = !{!8}
!8 = !{!9, !3}
!9 = !{!10}
!10 = !{i128 1, i128 13}
!11 = distinct !{!11, !12, !13}
!12 = !{!"llvm.loop.measurement", i128 12, !15}
!13 = !{!"llvm.loop.unroll.full"}
!14 = distinct !{i8 0}
!15 = distinct !{i8 0}

; CHECK: ![[R0]] = !{![[REC0:[0-9]+]]}
; CHECK: ![[REC0]] = !{i128 1, i128 2, ![[EMPTY:[0-9]+]], ![[SET0:[0-9]+]]}
; CHECK: ![[SET0]] = !{![[PT0:[0-9]+]]}
; CHECK: ![[PT0]] = !{![[OUTER:[0-9]+]], ![[AXIS0:[0-9]+]]}
; CHECK: ![[OUTER]] = !{i128 12, ![[OUTERORD:[0-9]+]]}
; CHECK: ![[OUTERORD]] = distinct !{i8 0}
; CHECK: ![[AXIS0]] = !{i128 12, ![[ZERO:[0-9]+]]}
; CHECK: ![[ZERO]] = !{i8 1, i32 0}
; CHECK: ![[S0]] = !{![[SITE0:[0-9]+]]}
; CHECK: ![[SITE0]] = !{![[CHAIN:[0-9]+]], ![[SET0]]}
; CHECK: ![[R1]] = !{![[REC1:[0-9]+]]}
; CHECK: ![[REC1]] = !{i128 1, i128 2, ![[EMPTY]], ![[SET1:[0-9]+]]}
; CHECK: ![[SET1]] = !{![[PT1:[0-9]+]]}
; CHECK: ![[PT1]] = !{![[OUTER]], ![[AXIS1:[0-9]+]]}
; CHECK: ![[AXIS1]] = !{i128 12, ![[ONE:[0-9]+]]}
; CHECK: ![[ONE]] = !{i8 1, i32 1}
; CHECK: ![[S1]] = !{![[SITE1:[0-9]+]]}
; CHECK: ![[SITE1]] = !{![[CHAIN]], ![[SET1]]}
