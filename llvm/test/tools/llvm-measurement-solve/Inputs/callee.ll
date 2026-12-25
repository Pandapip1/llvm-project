@acc = external thread_local global i64

define void @f(i1 %c) {
entry:
  br i1 %c, label %x, label %y, !measurement.block_cost !0
x:
  ret void, !measurement.block_cost !1
y:
  ret void, !measurement.block_cost !2
}

!0 = !{ptr @acc, i64 2}
!1 = !{ptr @acc, i64 5}
!2 = !{ptr @acc, i64 1}
