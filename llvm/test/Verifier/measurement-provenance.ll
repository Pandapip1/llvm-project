; RUN: not opt -passes=verify -disable-output %s 2>&1 | FileCheck %s

define void @invalid(ptr %p) {
; CHECK: expected a non-empty measurement tuple
  store i8 1, ptr %p, !llvm.measurement !0
; CHECK: expected a measurement record
  store i8 2, ptr %p, !llvm.measurement !1
; CHECK: expected a measurement record
  store i8 3, ptr %p, !llvm.measurement !2
; CHECK: duplicate measurement record
  store i8 4, ptr %p, !llvm.measurement !3
; CHECK: expected instance and region IDs in measurement record
  store i8 5, ptr %p, !llvm.measurement !6
; CHECK: expected instance and region IDs in measurement record
  store i8 6, ptr %p, !llvm.measurement !8
; CHECK: invalid measurement inline context
  store i8 7, ptr %p, !llvm.measurement !10
; CHECK: invalid measurement iteration set
  store i8 8, ptr %p, !llvm.measurement !12
; CHECK: invalid measurement iteration set
  store i8 9, ptr %p, !llvm.measurement !14
; CHECK: expected measurement call sites on a call
  store i8 10, ptr %p, !llvm.measurement.callsite !5
; CHECK: invalid measurement call site
  call void @callee(), !llvm.measurement.callsite !5
; CHECK: duplicate measurement call site
  call void @callee(), !llvm.measurement.callsite !17
; CHECK: invalid measurement iteration set
  store i8 11, ptr %p, !llvm.measurement !20
; CHECK: duplicate measurement record
  store i8 12, ptr %p, !llvm.measurement !25
; CHECK: duplicate measurement call site
  call void @callee(), !llvm.measurement.callsite !28
; CHECK: invalid measurement call site
  call void @callee(), !llvm.measurement.callsite !33
  ret void
}

!0 = !{}
!1 = !{i128 17, !49}
!49 = distinct !{i8 0}
!2 = distinct !{!2}
!3 = !{!4, !4}
!4 = !{i128 37, i128 31, !0, !5}
!5 = !{!0}
!6 = !{!7}
!7 = distinct !{!7}
!8 = !{!9}
!9 = !{i64 1, i128 31, !0, !5}
!10 = !{!11}
!11 = !{i128 1, i128 31, !5, !5}
!12 = !{!13}
!13 = !{i128 1, i128 31, !0, !0}
!14 = !{!15}
!15 = !{i128 1, i128 31, !0, !16}
!16 = !{!5}
!17 = !{!31, !31}
!18 = !{!19}
!19 = !{i128 41, i128 43}

!20 = !{!21}
!21 = !{i128 37, i128 31, !0, !22}
!22 = !{!23, !24}
!23 = distinct !{!1}
!24 = distinct !{!1}
!25 = !{!4, !26}
!26 = distinct !{i128 37, i128 31, !27, !5}
!27 = distinct !{}
!28 = !{!31, !32}
!29 = distinct !{!30}
!30 = distinct !{i128 41, i128 43}

!31 = !{!18, !5}
!32 = distinct !{!29, !5}
!33 = !{!34}
!34 = !{!18, !0}

declare void @callee()

define void @bad_loop_id() {
entry:
  br label %loop
loop:
; CHECK: expected measurement loop region ID
  br label %loop, !llvm.loop !35
}

!35 = distinct !{!35, !36}
!36 = !{!"llvm.loop.measurement", i64 12, !49}

define void @bad_ordinal(ptr %p) {
; CHECK: invalid measurement iteration set
  store i8 13, ptr %p, !llvm.measurement !37
; CHECK: invalid measurement iteration set
  store i8 14, ptr %p, !llvm.measurement !43
; CHECK: invalid measurement iteration set
  store i8 15, ptr %p, !llvm.measurement !54
  ret void
}

!37 = !{!38}
!38 = !{i128 1, i128 2, !0, !39}
!39 = !{!40}
!40 = !{!41}
!41 = !{i128 9, !42}
!42 = distinct !{i8 2, !42, !42}
!43 = !{!44}
!44 = !{i128 1, i128 2, !0, !45}
!45 = !{!46}
!46 = !{!47}
!47 = !{i128 9, !48}
!48 = !{i8 1, i64 4}

define void @shared_ordinal(i1 %again) {
entry:
  br label %first
first:
  br i1 %again, label %first, label %second, !llvm.loop !50
second:
; CHECK: measurement ordinal is bound to separate physical loops
  br i1 %again, label %second, label %exit, !llvm.loop !51
exit:
  ret void
}

!50 = distinct !{!50, !52}
!51 = distinct !{!51, !52}
!52 = !{!"llvm.loop.measurement", i128 1, !53}
!53 = distinct !{i8 0}

!54 = !{!55}
!55 = !{i128 1, i128 2, !0, !56}
!56 = !{!57}
!57 = !{!58}
!58 = !{i128 9, !59}
!59 = !{i8 255}
