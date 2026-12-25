; RUN: opt -passes=loop-bound-split -S < %s | FileCheck %s

define void @split(i64 %a, ptr noalias %src, ptr noalias %dst, i64 %n) {
; CHECK-LABEL: define void @split(
; CHECK: add nuw nsw i64 {{.*}}, !llvm.measurement ![[RA:[0-9]+]]
; CHECK: br i1 {{.*}}, !llvm.loop ![[LA:[0-9]+]]
; CHECK: add nuw nsw i64 {{.*}}, !llvm.measurement ![[RB:[0-9]+]]
; CHECK: br i1 {{.*}}, !llvm.loop ![[LB:[0-9]+]]
loop.ph:
  %b = call i64 @llvm.umax.i64(i64 %a, i64 1)
  br label %loop

loop:
  %iv = phi i64 [ %inc, %for.inc ], [ 0, %loop.ph ]
  %cmp = icmp ult i64 %iv, %b
  br i1 %cmp, label %if.then, label %if.else

if.then:
  %src.arrayidx = getelementptr inbounds i64, ptr %src, i64 %iv
  %val = load i64, ptr %src.arrayidx
  %dst.arrayidx = getelementptr inbounds i64, ptr %dst, i64 %iv
  store i64 %val, ptr %dst.arrayidx
  br label %for.inc

if.else:
  br label %for.inc

for.inc:
  %inc = add nuw nsw i64 %iv, 1, !llvm.measurement !0
  %cond = icmp sgt i64 %inc, %n
  br i1 %cond, label %exit, label %loop, !llvm.loop !7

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
; CHECK-DAG: ![[AXB]] = !{i128 12, ![[IDXB:[0-9]+]]}
; CHECK-DAG: ![[IDXB]] = !{i8 2, ![[OFFB:[0-9]+]], ![[ORDB:[0-9]+]]}
; CHECK-DAG: ![[OFFB]] = distinct !{i8 4}
; CHECK-DAG: ![[ORDB]] = distinct !{i8 0}
; CHECK-DAG: ![[OPTB:[0-9]+]] = !{!"llvm.loop.measurement", i128 12, ![[ORDB]]}
; CHECK-DAG: ![[LB]] = distinct !{![[LB]],{{.*}} ![[OPTB]]{{[,}]}}
