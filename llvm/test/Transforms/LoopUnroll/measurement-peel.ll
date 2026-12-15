; RUN: opt -S -passes=loop-unroll -unroll-force-peel-count=2 %s | FileCheck %s

declare void @visit(i64)

define void @peel(i64 %n) {
; CHECK-LABEL: define void @peel(
; CHECK: call void @visit(i64 0), !llvm.measurement ![[R0:[0-9]+]]
; CHECK: %[[SECOND:[a-zA-Z0-9.]+]] = add nuw i64 0, 1
; CHECK: call void @visit(i64 %[[SECOND]]), !llvm.measurement ![[R1:[0-9]+]]
; CHECK: call void @visit(i64 %{{.*}}), !llvm.measurement ![[R2:[0-9]+]]
; CHECK-NOT: call void @visit
; CHECK: ret void
entry:
  br label %body
body:
  %iv = phi i64 [ 0, %entry ], [ %next, %body ]
  call void @visit(i64 %iv), !llvm.measurement !0
  %next = add nuw i64 %iv, 1
  %more = icmp ult i64 %next, %n
  br i1 %more, label %body, label %exit, !llvm.loop !7
exit:
  ret void
}

!0 = !{!1}
!1 = !{i128 1, i128 2, !2, !3}
!2 = !{}
!3 = !{!4}
!4 = !{!5}
!5 = !{i128 12, !6}
!6 = distinct !{i8 0}
!7 = distinct !{!7, !8}
!8 = !{!"llvm.loop.measurement", i128 12, !6}

; CHECK: ![[R0]] = !{![[REC0:[0-9]+]]}
; CHECK: ![[REC0]] = !{i128 1, i128 2, ![[CTX:[0-9]+]], ![[SET0:[0-9]+]]}
; CHECK: ![[SET0]] = !{![[PT0:[0-9]+]]}
; CHECK: ![[PT0]] = !{![[AXIS0:[0-9]+]]}
; CHECK: ![[AXIS0]] = !{i128 12, ![[ZERO:[0-9]+]]}
; CHECK: ![[ZERO]] = !{i8 1, i32 0}
; CHECK: ![[R1]] = !{![[REC1:[0-9]+]]}
; CHECK: ![[REC1]] = !{i128 1, i128 2, ![[CTX]], ![[SET1:[0-9]+]]}
; CHECK: ![[SET1]] = !{![[PT1:[0-9]+]]}
; CHECK: ![[PT1]] = !{![[AXIS1:[0-9]+]]}
; CHECK: ![[AXIS1]] = !{i128 12, ![[ONE:[0-9]+]]}
; CHECK: ![[ONE]] = !{i8 1, i32 1}
; CHECK: ![[R2]] = !{![[REC2:[0-9]+]]}
; CHECK: ![[REC2]] = !{i128 1, i128 2, ![[CTX]], ![[SET2:[0-9]+]]}
; CHECK: ![[SET2]] = !{![[PT2:[0-9]+]]}
; CHECK: ![[PT2]] = !{![[AXIS2:[0-9]+]]}
; CHECK: ![[AXIS2]] = !{i128 12, ![[NEXT:[0-9]+]]}
; CHECK: ![[NEXT]] = !{i8 2, ![[BASE:[0-9]+]], ![[TWO:[0-9]+]]}
; CHECK: ![[BASE]] = !{i8 3, ![[ORD:[0-9]+]], ![[ONE]]}
; CHECK: ![[ORD]] = distinct !{i8 0}
; CHECK: ![[TWO]] = !{i8 1, i32 2}
