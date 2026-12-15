; RUN: opt -passes=verify -disable-output %s

define void @two_latches(i1 %choose, i1 %again) {
entry:
  br label %header
header:
  br i1 %choose, label %left, label %right
left:
  br i1 %again, label %header, label %exit, !llvm.loop !0
right:
  br i1 %again, label %header, label %exit, !llvm.loop !0
exit:
  ret void
}

!0 = distinct !{!0, !1}
!1 = !{!"llvm.loop.measurement", i128 1, !2}
!2 = distinct !{i8 0}
