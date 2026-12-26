; RUN: opt -passes=verify -disable-output %s
; RUN: not opt -passes=verify -disable-output %p/Inputs/measurement-lanes-invalid.ll 2>&1 | FileCheck %s

; CHECK: invalid measurement iteration set

define void @lanes() {
  ret void, !llvm.measurement !0
}

!0 = !{!1}
!1 = !{i128 1, i128 12, !2, !3}
!2 = !{}
!3 = !{!4}
!4 = !{!5}
!5 = !{i128 12, !6}
!6 = !{i8 2, !7, !8}
!7 = !{i8 3, !9, !10}
!8 = !{i8 5, !10}
!9 = distinct !{i8 0}
!10 = !{i8 3, !11, !12}
!11 = !{i8 6}
!12 = !{i8 1, i32 4}
