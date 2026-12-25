; RUN: opt -module-summary %s -o %t.bc
; RUN: llvm-measurement-solve --region=acc:12 --region=acc:13 %t.bc | FileCheck %s

; CHECK-DAG: min_iteration acc 12 = 6
; CHECK-DAG: min_iteration acc 13 = 2
; CHECK-DAG: external acc 13 indirect main {{[0-9]+}}
; CHECK-DAG: reach g1 main
; CHECK-DAG: reach g2 main
; CHECK-NOT: acc 14
; CHECK-NOT: reach h main

@acc = thread_local global i64 0
@void_table = global [2 x ptr] [ptr @g1, ptr @g2]
@int_table = global [1 x ptr] [ptr @h]

define void @g1() {
  ret void, !measurement.block_cost !30
}

define void @g2() {
  ret void, !measurement.block_cost !31
}

define i32 @h() {
  ret i32 0, !measurement.block_cost !32
}

define void @main(ptr %p, ptr %q, i64 %n) #0 {
entry:
  br label %loop, !measurement.block_cost !32
loop:
  %i = phi i64 [ 0, %entry ], [ %i.next, %loop ], !llvm.measurement !0
  call void %p(), !llvm.measurement !0
  %i.next = add i64 %i, 1, !llvm.measurement !0
  %c = icmp ult i64 %i.next, %n, !llvm.measurement !0
  br i1 %c, label %loop, label %empty, !llvm.loop !5, !measurement.block_cost !33, !llvm.measurement !0
empty:
  %j = phi i64 [ 0, %loop ], [ %j.next, %empty ], !llvm.measurement !10
  call void %q(i64 %j), !llvm.measurement !10
  %j.next = add i64 %j, 1, !llvm.measurement !10
  %d = icmp ult i64 %j.next, %n, !llvm.measurement !10
  br i1 %d, label %empty, label %unnamed, !llvm.loop !15, !measurement.block_cost !33, !llvm.measurement !10
unnamed:
  %k = phi i64 [ 0, %empty ], [ %k.next, %unnamed ], !llvm.measurement !20
  %k.next = add i64 %k, 1, !llvm.measurement !20
  %e = icmp ult i64 %k.next, %n, !llvm.measurement !20
  br i1 %e, label %unnamed, label %exit, !llvm.loop !25, !measurement.block_cost !33, !llvm.measurement !20
exit:
  ret void, !measurement.block_cost !32
}

attributes #0 = { "measurement-root"="acc" }

!llvm.measurement.min_iteration = !{!40, !41}

!0 = !{!1}
!1 = !{i128 1, i128 12, !2, !3}
!2 = !{}
!3 = !{!4}
!4 = !{!6}
!6 = !{i128 12, !7}
!7 = distinct !{i8 0}
!5 = distinct !{!5, !8}
!8 = !{!"llvm.loop.measurement", i128 12, !7}
!10 = !{!11}
!11 = !{i128 1, i128 13, !2, !12}
!12 = !{!13}
!13 = !{!16}
!16 = !{i128 13, !17}
!17 = distinct !{i8 0}
!15 = distinct !{!15, !18}
!18 = !{!"llvm.loop.measurement", i128 13, !17}
!20 = !{!21}
!21 = !{i128 1, i128 14, !2, !22}
!22 = !{!23}
!23 = !{!26}
!26 = !{i128 14, !27}
!27 = distinct !{i8 0}
!25 = distinct !{!25, !28}
!28 = !{!"llvm.loop.measurement", i128 14, !27}
!30 = !{ptr @acc, i64 9}
!31 = !{ptr @acc, i64 4}
!32 = !{ptr @acc, i64 1}
!33 = !{ptr @acc, i64 2}
!40 = !{ptr @acc, i128 12}
!41 = !{ptr @acc, i128 13}
