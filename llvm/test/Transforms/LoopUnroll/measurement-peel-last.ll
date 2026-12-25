; RUN: opt -p loop-unroll -unroll-full-max-count=0 -S %s | FileCheck %s

declare void @foo(i32)

define i32 @peel_last(i32 %n) {
; CHECK-LABEL: define i32 @peel_last(
; CHECK: call void @foo(i32 {{.*}}), !llvm.measurement ![[RL:[0-9]+]]
; CHECK: br i1 {{.*}}, !llvm.loop ![[LL:[0-9]+]]
; CHECK: call void @foo(i32 {{.*}}), !llvm.measurement ![[RP:[0-9]+]]
entry:
  %sub = add i32 %n, -1
  br label %loop

loop:
  %iv = phi i32 [ 0, %entry ], [ %iv.next, %loop ]
  %c = icmp eq i32 %iv, %sub
  %sel = select i1 %c, i32 1, i32 2
  call void @foo(i32 %sel), !llvm.measurement !0
  %iv.next = add i32 %iv, 1
  %ec = icmp ne i32 %iv.next, %n
  br i1 %ec, label %loop, label %exit, !llvm.loop !7

exit:
  %sel.lcssa = phi i32 [ %sel, %loop ]
  ret i32 %sel.lcssa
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

; CHECK-DAG: ![[RL]] = !{![[RECL:[0-9]+]]}
; CHECK-DAG: ![[RECL]] = !{i128 1, i128 2, !{{[0-9]+}}, ![[SETL:[0-9]+]]}
; CHECK-DAG: ![[SETL]] = !{![[PTL:[0-9]+]]}
; CHECK-DAG: ![[PTL]] = !{![[AXL:[0-9]+]]}
; CHECK-DAG: ![[AXL]] = !{i128 12, ![[ORDL:[0-9]+]]}
; CHECK-DAG: ![[ORDL]] = distinct !{i8 0}
; CHECK-DAG: ![[OPTL:[0-9]+]] = !{!"llvm.loop.measurement", i128 12, ![[ORDL]]}
; CHECK-DAG: ![[LL]] = distinct !{![[LL]],{{.*}} ![[OPTL]]{{[,}]}}
; CHECK-DAG: ![[RP]] = !{![[RECP:[0-9]+]]}
; CHECK-DAG: ![[RECP]] = !{i128 1, i128 2, !{{[0-9]+}}, ![[SETP:[0-9]+]]}
; CHECK-DAG: ![[SETP]] = !{![[PTP:[0-9]+]]}
; CHECK-DAG: ![[PTP]] = !{![[AXP:[0-9]+]]}
; CHECK-DAG: ![[AXP]] = !{i128 12, ![[IDXP:[0-9]+]]}
; CHECK-DAG: ![[IDXP]] = !{i8 2, ![[OFFP:[0-9]+]], ![[ZEROP:[0-9]+]]}
; CHECK-DAG: ![[OFFP]] = distinct !{i8 4}
; CHECK-DAG: ![[ZEROP]] = !{i8 1, i32 0}
