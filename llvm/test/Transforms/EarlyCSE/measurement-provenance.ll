; RUN: opt -passes=early-cse -S %s | FileCheck %s

define i32 @merge(ptr %p) {
; CHECK-LABEL: define i32 @merge(
; CHECK: %a = load i32, ptr %p, align 4, !llvm.measurement ![[BOTH:[0-9]+]]
; CHECK-NOT: load
; CHECK: ret i32
  %a = load i32, ptr %p, !llvm.measurement !0
  %b = load i32, ptr %p, !llvm.measurement !1
  %sum = add i32 %a, %b
  ret i32 %sum
}

define i32 @one_sided(i32 %x) {
; CHECK-LABEL: define i32 @one_sided(
; CHECK: %a = add i32 %x, 1, !llvm.measurement ![[RIGHT:[0-9]+]]
; CHECK-NOT: add i32 %x, 1
; CHECK: ret i32
  %a = add i32 %x, 1
  %b = add i32 %x, 1, !llvm.measurement !1
  %sum = add i32 %a, %b
  ret i32 %sum
}

define i32 @shared_record(ptr %p) {
; CHECK-LABEL: define i32 @shared_record(
; CHECK: %a = load i32, ptr %p, align 4, !llvm.measurement ![[SHARED:[0-9]+]]
; CHECK-NOT: load
; CHECK: ret i32
  %a = load i32, ptr %p, !llvm.measurement !5
  %b = load i32, ptr %p, !llvm.measurement !6
  %sum = add i32 %a, %b
  ret i32 %sum
}

declare i32 @callee(i32) memory(none) nounwind willreturn

define i32 @sites(i32 %x) {
; CHECK-LABEL: define i32 @sites(
; CHECK: %a = call i32 @callee(i32 %x), !llvm.measurement.callsite ![[SITES:[0-9]+]]
; CHECK-NOT: call i32
; CHECK: ret i32
  %a = call i32 @callee(i32 %x), !llvm.measurement.callsite !15
  %b = call i32 @callee(i32 %x), !llvm.measurement.callsite !16
  %sum = add i32 %a, %b
  ret i32 %sum
}

define i32 @overlap(ptr %p) {
; CHECK-LABEL: define i32 @overlap(
; CHECK: %a = load i32, ptr %p, align 4, !llvm.measurement ![[UNION:[0-9]+]]
; CHECK-NOT: load
; CHECK: ret i32
  %a = load i32, ptr %p, !llvm.measurement !19
  %b = load i32, ptr %p, !llvm.measurement !20
  %sum = add i32 %a, %b
  ret i32 %sum
}

!0 = !{!2, !3}
!1 = !{!3, !4}
!2 = !{i128 17, i128 11, !8, !9}
!3 = !{i128 23, i128 11, !10, !9}
!4 = !{i128 31, i128 13, !8, !12}
!5 = !{!7}
!6 = distinct !{!7}
!7 = !{i128 37, i128 11, !8, !9}
!8 = !{}
!9 = !{!8}
!10 = !{!11}
!11 = !{i128 17, i128 29}
!12 = !{!13}
!13 = !{!14}
!14 = !{i128 13, !33}
!15 = !{!30}
!16 = !{!31, !32}
!17 = !{!18}
!18 = !{i128 17, i128 41}
!19 = !{!4}
!20 = !{!21}
!21 = distinct !{i128 31, i128 13, !22, !23}
!22 = distinct !{}
!23 = !{!24, !26}
!24 = distinct !{!25}
!25 = distinct !{i128 13, !33}
!26 = !{!14, !29}
!27 = distinct !{!28}
!28 = distinct !{i128 17, i128 29}
!29 = !{i128 47, !34}
!30 = !{!10, !9}
!31 = !{!17, !9}
!32 = !{!27, !12}
!33 = distinct !{i8 0}
!34 = distinct !{i8 0}

; CHECK: ![[BOTH]] = !{![[A:[0-9]+]], ![[B:[0-9]+]], ![[C:[0-9]+]]}
; CHECK: ![[A]] = !{i128 17, i128 11, ![[EMPTY:[0-9]+]], ![[DIRECT:[0-9]+]]}
; CHECK: ![[EMPTY]] = !{}
; CHECK: ![[DIRECT]] = !{![[EMPTY]]}
; CHECK: ![[B]] = !{i128 23, i128 11, ![[CTX:[0-9]+]], ![[DIRECT]]}
; CHECK: ![[CTX]] = !{![[FRAME:[0-9]+]]}
; CHECK: ![[FRAME]] = !{i128 17, i128 29}
; CHECK: ![[C]] = !{i128 31, i128 13, ![[EMPTY]], ![[ITER:[0-9]+]]}
; CHECK: ![[ITER]] = !{![[POINT:[0-9]+]]}
; CHECK: ![[POINT]] = !{![[AXIS:[0-9]+]]}
; CHECK: ![[AXIS]] = !{i128 13, ![[ORD:[0-9]+]]}
; CHECK: ![[ORD]] = distinct !{i8 0}
; CHECK: ![[RIGHT]] = !{![[B]], ![[C]]}
; CHECK: ![[SHARED]] = !{![[REC:[0-9]+]]}
; CHECK: ![[REC]] = !{i128 37, i128 11, ![[EMPTY]], ![[DIRECT]]}
; CHECK: ![[SITES]] = !{![[S1:[0-9]+]], ![[S2:[0-9]+]]}
; CHECK: ![[S1]] = !{![[CTX]], ![[BOTHPTS:[0-9]+]]}
; CHECK: ![[BOTHPTS]] = !{![[EMPTY]], ![[POINT]]}
; CHECK: ![[S2]] = !{![[SECOND:[0-9]+]], ![[DIRECT]]}
; CHECK: ![[SECOND]] = !{![[SECOND_FRAME:[0-9]+]]}
; CHECK: ![[SECOND_FRAME]] = !{i128 17, i128 41}
; CHECK: ![[UNION]] = !{![[MERGED:[0-9]+]]}
; CHECK: ![[MERGED]] = !{i128 31, i128 13, ![[EMPTY]], ![[POINTS:[0-9]+]]}
; CHECK: ![[POINTS]] = !{![[POINT]], ![[NESTED:[0-9]+]]}
; CHECK: ![[NESTED]] = !{![[AXIS]], ![[INNER:[0-9]+]]}
; CHECK: ![[INNER]] = !{i128 47, ![[ORD2:[0-9]+]]}
; CHECK: ![[ORD2]] = distinct !{i8 0}
