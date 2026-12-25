; RUN: opt -passes=loop-versioning -S < %s | FileCheck %s

target datalayout = "e-m:o-i64:64-f80:128-n8:16:32:64-S128"

define void @f(ptr %a, ptr %b, ptr %c) {
; CHECK-LABEL: define void @f(
; CHECK: store i32 {{.*}}, !llvm.measurement ![[RA:[0-9]+]]
; CHECK: br i1 {{.*}}, !llvm.loop ![[LA:[0-9]+]]
; CHECK: store i32 {{.*}}, !llvm.measurement ![[RB:[0-9]+]]
; CHECK: br i1 {{.*}}, !llvm.loop ![[LB:[0-9]+]]
entry:
  br label %for.body

for.body:
  %ind = phi i64 [ 0, %entry ], [ %add, %for.body ]
  %arrayidxA = getelementptr inbounds i32, ptr %a, i64 %ind
  %loadA = load i32, ptr %arrayidxA, align 4
  %arrayidxB = getelementptr inbounds i32, ptr %b, i64 %ind
  %loadB = load i32, ptr %arrayidxB, align 4
  %mulC = mul i32 %loadA, %loadB
  %arrayidxC = getelementptr inbounds i32, ptr %c, i64 %ind
  store i32 %mulC, ptr %arrayidxC, align 4, !llvm.measurement !0
  %add = add nuw nsw i64 %ind, 1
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
