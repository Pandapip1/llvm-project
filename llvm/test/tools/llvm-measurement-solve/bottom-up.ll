; RUN: opt -module-summary %s -o %t.main.bc
; RUN: opt -module-summary %p/Inputs/callee.ll -o %t.callee.bc
; RUN: llvm-measurement-solve --region=acc:12 %t.main.bc %t.callee.bc | FileCheck %s

; CHECK-DAG: min_iteration acc 12 = 7
; CHECK-DAG: reach main main
; CHECK-DAG: reach f main

@acc = thread_local global i64 0

declare void @f(i1)

define void @main(i64 %n) #0 {
entry:
  br label %loop, !measurement.block_cost !10
loop:
  %i = phi i64 [ 0, %entry ], [ %i.next, %loop ], !llvm.measurement !0
  call void @f(i1 true), !llvm.measurement !0
  %i.next = add i64 %i, 1, !llvm.measurement !0
  %c = icmp ult i64 %i.next, %n, !llvm.measurement !0
  br i1 %c, label %loop, label %exit, !llvm.loop !5, !measurement.block_cost !11, !llvm.measurement !0
exit:
  ret void, !measurement.block_cost !10
}

attributes #0 = { "measurement-root"="acc" }

!llvm.measurement.min_iteration = !{!20}

!0 = !{!1}
!1 = !{i128 1, i128 12, !2, !3}
!2 = !{}
!3 = !{!4}
!4 = !{!6}
!6 = !{i128 12, !7}
!7 = distinct !{i8 0}
!5 = distinct !{!5, !8}
!8 = !{!"llvm.loop.measurement", i128 12, !7}
!10 = !{ptr @acc, i64 1}
!11 = !{ptr @acc, i64 4}
!20 = !{ptr @acc, i128 12}
