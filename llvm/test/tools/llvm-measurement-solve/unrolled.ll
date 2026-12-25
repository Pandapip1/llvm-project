; RUN: opt -module-summary %s -o %t.bc
; RUN: llvm-measurement-solve --region=acc:12 %t.bc | FileCheck %s

; CHECK: min_iteration acc 12 = 3
; CHECK: external acc 12 callee main b
; CHECK-NOT: external acc 12 callee main a

@acc = thread_local global i64 0

declare void @a()
declare void @b()

define void @main(i64 %n) #0 {
entry:
  br label %loop, !measurement.block_cost !30
loop:
  %i = phi i64 [ 0, %entry ], [ %i.next, %loop ]
  call void @a(), !llvm.measurement !0
  call void @b(), !llvm.measurement !10
  %i.next = add i64 %i, 2
  %c = icmp ult i64 %i.next, %n
  br i1 %c, label %loop, label %second, !llvm.loop !20, !measurement.block_cost !31, !measurement.class_cost !32
second:
  %k = phi i64 [ 0, %loop ], [ %k.next, %second ], !llvm.measurement !40
  %k.next = add i64 %k, 1, !llvm.measurement !40
  %d = icmp ult i64 %k.next, %n, !llvm.measurement !40
  br i1 %d, label %second, label %exit, !llvm.loop !45, !measurement.block_cost !33, !llvm.measurement !40
exit:
  ret void, !measurement.block_cost !30
}

attributes #0 = { "measurement-root"="acc" }

!llvm.measurement.min_iteration = !{!50}

!0 = !{!1}
!1 = !{i128 1, i128 12, !2, !3}
!2 = !{}
!3 = !{!4}
!4 = !{!5}
!5 = !{i128 12, !6}
!6 = !{i8 2, !7, !8}
!7 = !{i8 3, !9, !11}
!8 = !{i8 1, i32 0}
!9 = distinct !{i8 0}
!11 = !{i8 1, i32 2}
!10 = !{!12}
!12 = !{i128 1, i128 12, !2, !13}
!13 = !{!14}
!14 = !{!15}
!15 = !{i128 12, !16}
!16 = !{i8 2, !7, !17}
!17 = !{i8 1, i32 1}
!20 = distinct !{!20, !21}
!21 = !{!"llvm.loop.measurement", i128 12, !9}
!30 = !{ptr @acc, i64 1}
!31 = !{ptr @acc, i64 7}
!32 = !{i32 1, ptr @acc, i64 5, i32 2, ptr @acc, i64 1, i32 3, ptr @acc, i64 1}
!33 = !{ptr @acc, i64 9}
!40 = !{!41}
!41 = !{i128 1, i128 12, !2, !42}
!42 = !{!43}
!43 = !{!44}
!44 = !{i128 12, !46}
!46 = distinct !{i8 0}
!45 = distinct !{!45, !47}
!47 = !{!"llvm.loop.measurement", i128 12, !46}
!50 = !{ptr @acc, i128 12}
