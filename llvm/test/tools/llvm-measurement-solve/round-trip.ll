; RUN: opt -module-summary %s -o %t.bc
; RUN: llvm-dis %t.bc -o %t.ll
; RUN: FileCheck %s < %t.ll
; RUN: llvm-as %t.ll -o %t2.bc
; RUN: llvm-dis %t2.bc -o %t2.ll
; RUN: grep "^\^[0-9]* = gv:" %t.ll > %t.gv
; RUN: grep "^\^[0-9]* = gv:" %t2.ll > %t2.gv
; RUN: diff %t.gv %t2.gv
; RUN: llvm-bcanalyzer -dump %t.bc | FileCheck %s --check-prefix=BC

; CHECK: ^{{[0-9]+}} = gv: (name: "main", {{.*}}measurementGraph: (
; CHECK-NOT: ^{{[0-9]+}} = gv: (name: "plain", {{.*}}measurementGraph
; BC: <MEASUREMENT_GRAPH

@acc = thread_local global i64 0

define void @plain() {
  ret void
}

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
