; RUN: opt -passes=loop-unroll-and-jam -allow-unroll-and-jam -unroll-and-jam-count=2 < %s -S | FileCheck %s

target datalayout = "e-m:e-p:32:32-i64:64-v128:64:128-a:0:32-n32-S64"

define void @jam(i32 %I, i32 %J, ptr noalias nocapture %A, ptr noalias nocapture readonly %B) {
; CHECK-LABEL: define void @jam(
; CHECK-DAG: add i32 {{.*}}, !llvm.measurement ![[RA:[0-9]+]]
; CHECK-DAG: add i32 {{.*}}, !llvm.measurement ![[RB:[0-9]+]]
; CHECK-DAG: store i32 {{.*}}, !llvm.measurement ![[SA:[0-9]+]]
; CHECK-DAG: store i32 {{.*}}, !llvm.measurement ![[SB:[0-9]+]]
entry:
  %cmp = icmp ne i32 %J, 0
  %cmp122 = icmp ne i32 %I, 0
  %or.cond = and i1 %cmp, %cmp122
  br i1 %or.cond, label %for.outer.preheader, label %for.end

for.outer.preheader:
  br label %for.outer

for.outer:
  %i.us = phi i32 [ %add8.us, %for.latch ], [ 0, %for.outer.preheader ]
  br label %for.inner

for.inner:
  %j.us = phi i32 [ 0, %for.outer ], [ %inc.us, %for.inner ]
  %sum1.us = phi i32 [ 0, %for.outer ], [ %add.us, %for.inner ]
  %arrayidx.us = getelementptr inbounds i32, ptr %B, i32 %j.us
  %0 = load i32, ptr %arrayidx.us, align 4
  %add.us = add i32 %0, %sum1.us, !llvm.measurement !0
  %inc.us = add nuw i32 %j.us, 1
  %exitcond = icmp eq i32 %inc.us, %J
  br i1 %exitcond, label %for.latch, label %for.inner, !llvm.loop !20

for.latch:
  %add.us.lcssa = phi i32 [ %add.us, %for.inner ]
  %arrayidx6.us = getelementptr inbounds i32, ptr %A, i32 %i.us
  store i32 %add.us.lcssa, ptr %arrayidx6.us, align 4, !llvm.measurement !10
  %add8.us = add nuw i32 %i.us, 1
  %exitcond25 = icmp eq i32 %add8.us, 4
  br i1 %exitcond25, label %for.end.loopexit, label %for.outer, !llvm.loop !22

for.end.loopexit:
  br label %for.end

for.end:
  ret void
}

!0 = !{!1}
!1 = !{i128 1, i128 2, !2, !3}
!2 = !{}
!3 = !{!4}
!4 = !{!5, !7}
!5 = !{i128 11, !6}
!6 = distinct !{i8 0}
!7 = !{i128 12, !8}
!8 = distinct !{i8 0}
!10 = !{!11}
!11 = !{i128 1, i128 3, !2, !12}
!12 = !{!13}
!13 = !{!5}
!20 = distinct !{!20, !21}
!21 = !{!"llvm.loop.measurement", i128 12, !8}
!22 = distinct !{!22, !23, !24, !25, !26}
!23 = !{!"llvm.loop.measurement", i128 11, !6}
!24 = !{!"llvm.loop.unroll_and_jam.enable"}
!25 = !{!"llvm.loop.unroll_and_jam.followup_outer", !{!"FollowupOuter"}}
!26 = !{!"llvm.loop.unroll_and_jam.followup_inner", !{!"FollowupInner"}}

; CHECK-DAG: ![[RA]] = !{![[RECA:[0-9]+]]}
; CHECK-DAG: ![[RECA]] = !{i128 1, i128 2, !{{[0-9]+}}, ![[SETA:[0-9]+]]}
; CHECK-DAG: ![[SETA]] = !{![[PTA:[0-9]+]]}
; CHECK-DAG: ![[PTA]] = !{![[AXOA:[0-9]+]], ![[AXI:[0-9]+]]}
; CHECK-DAG: ![[AXOA]] = !{i128 11, ![[IDXA:[0-9]+]]}
; CHECK-DAG: ![[IDXA]] = !{i8 2, ![[MUL:[0-9]+]], ![[UA:[0-9]+]]}
; CHECK-DAG: ![[MUL]] = !{i8 3, ![[ORDO:[0-9]+]], ![[TWO:[0-9]+]]}
; CHECK-DAG: ![[TWO]] = !{i8 1, i32 2}
; CHECK-DAG: ![[AXI]] = !{i128 12, ![[ORDI:[0-9]+]]}
; CHECK-DAG: ![[RB]] = !{![[RECB:[0-9]+]]}
; CHECK-DAG: ![[RECB]] = !{i128 1, i128 2, !{{[0-9]+}}, ![[SETB:[0-9]+]]}
; CHECK-DAG: ![[SETB]] = !{![[PTB:[0-9]+]]}
; CHECK-DAG: ![[PTB]] = !{![[AXOB:[0-9]+]], ![[AXI]]}
; CHECK-DAG: ![[AXOB]] = !{i128 11, ![[IDXB:[0-9]+]]}
; CHECK-DAG: ![[IDXB]] = !{i8 2, ![[MUL]], ![[UB:[0-9]+]]}
; CHECK-DAG: ![[UA]] = !{i8 1, i32 {{[01]}}}
; CHECK-DAG: ![[UB]] = !{i8 1, i32 {{[01]}}}
; CHECK-DAG: ![[ORDO]] = distinct !{i8 0}
; CHECK-DAG: ![[ORDI]] = distinct !{i8 0}
; CHECK-DAG: ![[OPTO:[0-9]+]] = !{!"llvm.loop.measurement", i128 11, ![[ORDO]]}
; CHECK-DAG: ![[OPTI:[0-9]+]] = !{!"llvm.loop.measurement", i128 12, ![[ORDI]]}
; CHECK-DAG: ![[LO:[0-9]+]] = distinct !{![[LO]],{{.*}} ![[OPTO]]{{[,}]}}
; CHECK-DAG: ![[LI:[0-9]+]] = distinct !{![[LI]],{{.*}} ![[OPTI]]{{[,}]}}
; CHECK-DAG: ![[SA]] = !{![[RECSA:[0-9]+]]}
; CHECK-DAG: ![[RECSA]] = !{i128 1, i128 3, !{{[0-9]+}}, ![[SETSA:[0-9]+]]}
; CHECK-DAG: ![[SETSA]] = !{![[PTSA:[0-9]+]]}
; CHECK-DAG: ![[PTSA]] = !{!{{[0-9]+}}}
; CHECK-DAG: ![[SB]] = !{![[RECSB:[0-9]+]]}
; CHECK-DAG: ![[RECSB]] = !{i128 1, i128 3, !{{[0-9]+}}, ![[SETSB:[0-9]+]]}
; CHECK-DAG: ![[SETSB]] = !{![[PTSB:[0-9]+]]}
; CHECK-DAG: ![[PTSB]] = !{!{{[0-9]+}}}
; CHECK-DAG: !{!"FollowupOuter"}
; CHECK-DAG: !{!"FollowupInner"}
