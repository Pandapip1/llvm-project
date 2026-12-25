; RUN: opt -passes='loop-mssa(simple-loop-unswitch<nontrivial>),verify<loops>' -S < %s | FileCheck %s

declare void @visit(i64)
declare void @a()
declare void @b()

define void @f(i1 %c, i64 %n) {
; CHECK-LABEL: define void @f(
; CHECK: call void @visit(i64 {{.*}}), !llvm.measurement ![[RA:[0-9]+]]
; CHECK: br i1 {{.*}}, !llvm.loop ![[LA:[0-9]+]]
; CHECK: call void @visit(i64 {{.*}}), !llvm.measurement ![[RB:[0-9]+]]
; CHECK: br i1 {{.*}}, !llvm.loop ![[LB:[0-9]+]]
entry:
  br label %loop

loop:
  %iv = phi i64 [ 0, %entry ], [ %next, %latch ]
  br i1 %c, label %then, label %else

then:
  call void @a()
  br label %latch

else:
  call void @b()
  br label %latch

latch:
  call void @visit(i64 %iv), !llvm.measurement !0
  %next = add nuw i64 %iv, 1
  %more = icmp ult i64 %next, %n
  br i1 %more, label %loop, label %exit, !llvm.loop !7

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

; CHECK-DAG: ![[RA]] = !{![[RECA:[0-9]+]]}
; CHECK-DAG: ![[RECA]] = !{i128 1, i128 2, !{{[0-9]+}}, ![[SETA:[0-9]+]]}
; CHECK-DAG: ![[SETA]] = !{![[PTA:[0-9]+]]}
; CHECK-DAG: ![[PTA]] = !{![[AXA:[0-9]+]]}
; CHECK-DAG: ![[AXA]] = !{i128 12, ![[ORDA:[0-9]+]]}
; CHECK-DAG: ![[ORDA]] = distinct !{i8 0}
; CHECK-DAG: ![[OPTA:[0-9]+]] = !{!"llvm.loop.measurement", i128 12, ![[ORDA]]}
; CHECK-DAG: ![[LA]] = distinct !{![[LA]],{{.*}} ![[OPTA]]{{[,}]}}
; CHECK-DAG: ![[RB]] = !{![[RECB:[0-9]+]]}
; CHECK-DAG: ![[RECB]] = !{i128 1, i128 2, !{{[0-9]+}}, ![[SETB:[0-9]+]]}
; CHECK-DAG: ![[SETB]] = !{![[PTB:[0-9]+]]}
; CHECK-DAG: ![[PTB]] = !{![[AXB:[0-9]+]]}
; CHECK-DAG: ![[AXB]] = !{i128 12, ![[ORDB:[0-9]+]]}
; CHECK-DAG: ![[ORDB]] = distinct !{i8 0}
; CHECK-DAG: ![[OPTB:[0-9]+]] = !{!"llvm.loop.measurement", i128 12, ![[ORDB]]}
; CHECK-DAG: ![[LB]] = distinct !{![[LB]],{{.*}} ![[OPTB]]{{[,}]}}
