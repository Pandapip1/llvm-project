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

!5 = !{!7}
!6 = distinct !{!7}
!7 = distinct !{!7}

!0 = !{!2, !3}
!1 = !{!3, !4}
!2 = !{i128 17}
!3 = !{i128 23}
!4 = !{i128 31}

; CHECK: ![[BOTH]] = !{![[A:[0-9]+]], ![[B:[0-9]+]], ![[C:[0-9]+]]}
; CHECK: ![[A]] = !{i128 17}
; CHECK: ![[B]] = !{i128 23}
; CHECK: ![[C]] = !{i128 31}
; CHECK: ![[RIGHT]] = !{![[B]], ![[C]]}
; CHECK: ![[SHARED]] = !{![[REC:[0-9]+]]}
; CHECK: ![[REC]] = distinct !{![[REC]]}
