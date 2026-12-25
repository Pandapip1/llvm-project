; RUN: opt -passes=loop-unroll -unroll-runtime -unroll-count=4 -unroll-runtime-epilog=true -S %s | FileCheck %s

define void @runtime(ptr %p, i64 %n) {
entry:
  br label %body

body:
  %iv = phi i64 [ 0, %entry ], [ %next, %body ]
  %addr = getelementptr inbounds i64, ptr %p, i64 %iv
  store i64 %iv, ptr %addr, align 8, !llvm.measurement !0
  %next = add nuw i64 %iv, 1
  %more = icmp ult i64 %next, %n
  br i1 %more, label %body, label %exit, !llvm.loop !7

exit:
  ret void
}

; CHECK-LABEL: define void @runtime(
; CHECK: body.epil:
; CHECK: store i64 {{.*}}, !llvm.measurement ![[RE:[0-9]+]]
; CHECK: br i1 {{.*}}, !llvm.loop ![[LE:[0-9]+]]

!0 = !{!1}
!1 = !{i128 1, i128 2, !2, !3}
!2 = !{}
!3 = !{!4}
!4 = !{!5}
!5 = !{i128 12, !6}
!6 = distinct !{i8 0}
!7 = distinct !{!7, !8, !9}
!8 = !{!"llvm.loop.measurement", i128 12, !6}
!9 = !{!"llvm.loop.unroll.followup_remainder", !{!"FollowupRemainder"}}

; CHECK-DAG: ![[RE]] = !{![[RECE:[0-9]+]]}
; CHECK-DAG: ![[RECE]] = !{i128 1, i128 2, !{{[0-9]+}}, ![[SETE:[0-9]+]]}
; CHECK-DAG: ![[SETE]] = !{![[PTE:[0-9]+]]}
; CHECK-DAG: ![[PTE]] = !{![[AXE:[0-9]+]]}
; CHECK-DAG: ![[AXE]] = !{i128 12, ![[IDXE:[0-9]+]]}
; CHECK-DAG: ![[IDXE]] = !{i8 2, ![[OFFE:[0-9]+]], ![[ORDE:[0-9]+]]}
; CHECK-DAG: ![[OFFE]] = distinct !{i8 4}
; CHECK-DAG: ![[ORDE]] = distinct !{i8 0}
; CHECK-DAG: ![[OPTE:[0-9]+]] = !{!"llvm.loop.measurement", i128 12, ![[ORDE]]}
; CHECK-DAG: ![[LE]] = distinct !{![[LE]],{{.*}} ![[OPTE]]{{[,}]}}
; CHECK-DAG: !{!"FollowupRemainder"}
