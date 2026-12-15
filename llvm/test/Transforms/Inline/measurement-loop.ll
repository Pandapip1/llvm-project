; RUN: opt -passes=always-inline -S %s | FileCheck %s

declare void @visit(i64)

define internal void @inner(i64 %n) alwaysinline {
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

define void @twice(i64 %n) {
; CHECK-LABEL: define void @twice(
; CHECK: call void @visit(i64 {{.*}}), !llvm.measurement ![[R0:[0-9]+]]
; CHECK: br i1 {{.*}}, !llvm.loop ![[L0:[0-9]+]]
; CHECK: call void @visit(i64 {{.*}}), !llvm.measurement ![[R1:[0-9]+]]
; CHECK: br i1 {{.*}}, !llvm.loop ![[L1:[0-9]+]]
  call void @inner(i64 %n)
  call void @inner(i64 %n)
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
; CHECK: ![[SET0]] = !{![[POINT0:[0-9]+]]}
; CHECK: ![[POINT0]] = !{![[A0:[0-9]+]]}
; CHECK: ![[A0]] = !{i128 12, ![[O0:[0-9]+]]}
; CHECK: ![[O0]] = distinct !{i8 0}
; CHECK: ![[L0]] = distinct !{![[L0]], ![[TAG0:[0-9]+]]}
; CHECK: ![[TAG0]] = !{!"llvm.loop.measurement", i128 12, ![[O0]]}
; CHECK: ![[R1]] = !{![[REC1:[0-9]+]]}
; CHECK: ![[REC1]] = !{i128 1, i128 2, ![[CTX]], ![[SET1:[0-9]+]]}
; CHECK: ![[SET1]] = !{![[POINT1:[0-9]+]]}
; CHECK: ![[POINT1]] = !{![[A1:[0-9]+]]}
; CHECK: ![[A1]] = !{i128 12, ![[O1:[0-9]+]]}
; CHECK: ![[O1]] = distinct !{i8 0}
; CHECK: ![[L1]] = distinct !{![[L1]], ![[TAG1:[0-9]+]]}
; CHECK: ![[TAG1]] = !{!"llvm.loop.measurement", i128 12, ![[O1]]}
