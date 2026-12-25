; RUN: opt -passes=loop-distribute -verify-loop-info -verify-dom-info -S < %s | FileCheck %s

define void @f(ptr %a, ptr %b, ptr %c, ptr %d, ptr %e) {
; CHECK-LABEL: define void @f(
; CHECK: store i32 {{.*}}, !llvm.measurement ![[RA:[0-9]+]]
; CHECK: br i1 {{.*}}, !llvm.loop ![[LA:[0-9]+]]
; CHECK: store i32 {{.*}}, !llvm.measurement ![[RB:[0-9]+]]
; CHECK: br i1 {{.*}}, !llvm.loop ![[LB:[0-9]+]]
; CHECK: store i32 {{.*}}, !llvm.measurement ![[RC:[0-9]+]]
; CHECK: br i1 {{.*}}, !llvm.loop ![[LC:[0-9]+]]
entry:
  br label %for.body

for.body:
  %ind = phi i64 [ 0, %entry ], [ %add, %for.body ]
  %arrayidxA = getelementptr inbounds i32, ptr %a, i64 %ind
  %loadA = load i32, ptr %arrayidxA, align 4
  %arrayidxB = getelementptr inbounds i32, ptr %b, i64 %ind
  %loadB = load i32, ptr %arrayidxB, align 4
  %mulA = mul i32 %loadB, %loadA
  %add = add nuw nsw i64 %ind, 1
  %arrayidxA_plus_4 = getelementptr inbounds i32, ptr %a, i64 %add
  store i32 %mulA, ptr %arrayidxA_plus_4, align 4, !llvm.measurement !0
  %arrayidxD = getelementptr inbounds i32, ptr %d, i64 %ind
  %loadD = load i32, ptr %arrayidxD, align 4
  %arrayidxE = getelementptr inbounds i32, ptr %e, i64 %ind
  %loadE = load i32, ptr %arrayidxE, align 4
  %mulC = mul i32 %loadD, %loadE
  %arrayidxC = getelementptr inbounds i32, ptr %c, i64 %ind
  store i32 %mulC, ptr %arrayidxC, align 4, !llvm.measurement !0
  %exitcond = icmp eq i64 %add, 20
  br i1 %exitcond, label %for.end, label %for.body, !llvm.loop !7

for.end:
  ret void
}

!0 = !{!1}
!1 = !{i128 1, i128 2, !2, !3}
!2 = !{}
!3 = !{!4}
!4 = !{!5}
!5 = !{i128 12, !6}
!6 = distinct !{i8 0}
!7 = distinct !{!7, !8, !9, !10, !11, !12, !13}
!8 = !{!"llvm.loop.measurement", i128 12, !6}
!9 = !{!"llvm.loop.distribute.enable", i1 true}
!10 = !{!"llvm.loop.distribute.followup_all", !{!"FollowupAll"}}
!11 = !{!"llvm.loop.distribute.followup_coincident", !{!"FollowupCoincident", i1 false}}
!12 = !{!"llvm.loop.distribute.followup_sequential", !{!"FollowupSequential", i32 8}}
!13 = !{!"llvm.loop.distribute.followup_fallback", !{!"FollowupFallback"}}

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
; CHECK-DAG: ![[RC]] = !{![[RECC:[0-9]+]]}
; CHECK-DAG: ![[RECC]] = !{i128 1, i128 2, !{{[0-9]+}}, ![[SETC:[0-9]+]]}
; CHECK-DAG: ![[SETC]] = !{![[PTC:[0-9]+]]}
; CHECK-DAG: ![[PTC]] = !{![[AXC:[0-9]+]]}
; CHECK-DAG: ![[AXC]] = !{i128 12, ![[ORDC:[0-9]+]]}
; CHECK-DAG: ![[ORDC]] = distinct !{i8 0}
; CHECK-DAG: ![[OPTC:[0-9]+]] = !{!"llvm.loop.measurement", i128 12, ![[ORDC]]}
; CHECK-DAG: ![[LC]] = distinct !{![[LC]],{{.*}} ![[OPTC]]{{[,}]}}
