; RUN: not opt -module-summary %s -o %t.bc 2>&1 | FileCheck %s

; CHECK: measurement graph of main: the vector width depends on vscale, which the function's vscale_range does not pin

@acc = thread_local global i64 0

define void @main(i64 %n) #0 {
entry:
  br label %loop, !measurement.block_cost !10
loop:
  %i = phi i64 [ 0, %entry ], [ %i.next, %loop ], !llvm.measurement !0
  %i.next = add i64 %i, 1, !llvm.measurement !0
  %c = icmp ult i64 %i.next, %n, !llvm.measurement !0
  br i1 %c, label %loop, label %exit, !llvm.loop !5, !measurement.block_cost !11, !llvm.measurement !0
exit:
  ret void, !measurement.block_cost !10
}

attributes #0 = { "measurement-root"="acc" vscale_range(1,16) }

!llvm.measurement.min_iteration = !{!20}

!0 = !{!1}
!1 = !{i128 1, i128 12, !2, !3}
!2 = !{}
!3 = !{!4}
!4 = !{!6}
!6 = !{i128 12, !9}
!9 = !{i8 2, !12, !13}
!12 = !{i8 3, !7, !14}
!13 = !{i8 5, !14}
!14 = !{i8 3, !15, !16}
!15 = !{i8 6}
!16 = !{i8 1, i32 4}
!7 = distinct !{i8 0}
!5 = distinct !{!5, !8}
!8 = !{!"llvm.loop.measurement", i128 12, !7}
!10 = !{ptr @acc, i64 1}
!11 = !{ptr @acc, i64 19}
!20 = !{ptr @acc, i128 12}
