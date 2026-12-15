; RUN: opt -passes=always-inline -S %s | FileCheck %s

declare i32 @leaf(i32)

define internal i32 @inner(i32 %x) alwaysinline {
  %v = call i32 @leaf(i32 %x), !llvm.measurement !0, !llvm.measurement.callsite !6
  %y = add i32 %v, 2
  ret i32 %y
}

define i32 @caller(i32 %x) {
; CHECK-LABEL: define i32 @caller(
; CHECK: call i32 @leaf(i32 %x), !llvm.measurement ![[ALL:[0-9]+]], !llvm.measurement.callsite ![[SITES:[0-9]+]]
; CHECK: add i32 {{.*}}, 2, !llvm.measurement ![[PARENT:[0-9]+]]
  %y = call i32 @inner(i32 %x), !llvm.measurement !9, !llvm.measurement.callsite !11
  ret i32 %y
}

define i32 @outside(i32 %x) {
; CHECK-LABEL: define i32 @outside(
; CHECK: call i32 @leaf(i32 %x), !llvm.measurement ![[CHILD:[0-9]+]], !llvm.measurement.callsite ![[NESTED:[0-9]+]]
; CHECK: add i32 {{.*}}, 2{{$}}
  %y = call i32 @inner(i32 %x), !llvm.measurement.callsite !16
  ret i32 %y
}

!0 = !{!1}
!1 = !{i128 1, i128 2, !2, !4}
!2 = !{!3}
!3 = !{i128 3, i128 4}
!4 = !{!5}
!5 = !{}
!6 = !{!7}
!7 = !{!8}
!8 = !{i128 1, i128 5}
!9 = !{!10}
!10 = !{i128 6, i128 7, !5, !4}
!11 = !{!12, !14}
!12 = !{!13}
!13 = !{i128 6, i128 8}
!14 = !{!15}
!15 = !{i128 6, i128 9}
!16 = !{!17}
!17 = !{!18}
!18 = !{i128 10, i128 11}

; CHECK: ![[ALL]] = !{![[FIRST:[0-9]+]], ![[SECOND:[0-9]+]], ![[OUTER:[0-9]+]]}
; CHECK: ![[FIRST]] = !{i128 1, i128 2, ![[LEFT:[0-9]+]], ![[SET:[0-9]+]]}
; CHECK: ![[LEFT]] = !{![[SITE1:[0-9]+]], ![[INNER:[0-9]+]]}
; CHECK: ![[SITE1]] = !{i128 6, i128 8}
; CHECK: ![[INNER]] = !{i128 3, i128 4}
; CHECK: ![[SET]] = !{![[EMPTY:[0-9]+]]}
; CHECK: ![[EMPTY]] = !{}
; CHECK: ![[SECOND]] = !{i128 1, i128 2, ![[RIGHT:[0-9]+]], ![[SET]]}
; CHECK: ![[RIGHT]] = !{![[SITE2:[0-9]+]], ![[INNER]]}
; CHECK: ![[SITE2]] = !{i128 6, i128 9}
; CHECK: ![[OUTER]] = !{i128 6, i128 7, ![[EMPTY]], ![[SET]]}
; CHECK: ![[SITES]] = !{![[CALL1:[0-9]+]], ![[CALL2:[0-9]+]]}
; CHECK: ![[CALL1]] = !{![[SITE1]], ![[LEAF:[0-9]+]]}
; CHECK: ![[LEAF]] = !{i128 1, i128 5}
; CHECK: ![[CALL2]] = !{![[SITE2]], ![[LEAF]]}
; CHECK: ![[PARENT]] = !{![[OUTER]]}
; CHECK: ![[CHILD]] = !{![[CONTRIB:[0-9]+]]}
; CHECK: ![[CONTRIB]] = !{i128 1, i128 2, ![[PATH:[0-9]+]], ![[SET]]}
; CHECK: ![[PATH]] = !{![[SITE3:[0-9]+]], ![[INNER]]}
; CHECK: ![[SITE3]] = !{i128 10, i128 11}
; CHECK: ![[NESTED]] = !{![[CALL3:[0-9]+]]}
; CHECK: ![[CALL3]] = !{![[SITE3]], ![[LEAF]]}
