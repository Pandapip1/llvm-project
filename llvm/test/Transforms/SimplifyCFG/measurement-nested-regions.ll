; RUN: opt -passes='simplifycfg<hoist-common-insts;sink-common-insts>' -S %s | FileCheck %s

declare void @a(i32)
declare void @b(i32)
declare void @c()
declare void @d()

define i32 @merge(i32 %x) {
; CHECK-LABEL: define i32 @merge(
; CHECK: %a = add i32 %x, 1, !llvm.measurement ![[OUTERONLY:[0-9]+]]
; CHECK: %b = mul i32 %a, 3, !llvm.measurement ![[BOTH:[0-9]+]]
; CHECK: ret i32 %b
entry:
  %a = add i32 %x, 1, !llvm.measurement !0
  br label %next
next:
  %b = mul i32 %a, 3, !llvm.measurement !1
  ret i32 %b
}

define void @hoist(i1 %p, i32 %x) {
; CHECK-LABEL: define void @hoist(
; CHECK: add i32 %x, 1, !llvm.measurement ![[HOISTED:[0-9]+]]
; CHECK-NOT: add i32 %x, 1
; CHECK: ret void
entry:
  br i1 %p, label %then, label %else
then:
  %v = add i32 %x, 1, !llvm.measurement !1
  call void @a(i32 %v)
  ret void
else:
  %w = add i32 %x, 1, !llvm.measurement !2
  call void @b(i32 %w)
  ret void
}

define i32 @sink(i1 %p, i32 %x) {
; CHECK-LABEL: define i32 @sink(
; CHECK: add i32 %x, 1, !llvm.measurement ![[HOISTED]]
; CHECK-NOT: add i32 %x, 1
; CHECK: ret i32
entry:
  br i1 %p, label %then, label %else
then:
  call void @c()
  %v = add i32 %x, 1, !llvm.measurement !1
  br label %end
else:
  call void @d()
  %w = add i32 %x, 1, !llvm.measurement !2
  br label %end
end:
  %r = phi i32 [ %v, %then ], [ %w, %else ]
  ret i32 %r
}

!0 = !{!3}
!1 = !{!3, !4}
!2 = !{!3, !5}
!3 = !{i128 1, i128 10, !6, !7}
!4 = !{i128 1, i128 11, !6, !7}
!5 = !{i128 1, i128 12, !6, !7}
!6 = !{}
!7 = !{!6}

; CHECK-DAG: ![[OUTER:[0-9]+]] = !{i128 1, i128 10, ![[CTX:[0-9]+]], ![[SET:[0-9]+]]}
; CHECK-DAG: ![[A:[0-9]+]] = !{i128 1, i128 11, ![[CTX]], ![[SET]]}
; CHECK-DAG: ![[B:[0-9]+]] = !{i128 1, i128 12, ![[CTX]], ![[SET]]}
; CHECK-DAG: ![[OUTERONLY]] = !{![[OUTER]]}
; CHECK-DAG: ![[BOTH]] = !{![[OUTER]], ![[A]]}
; CHECK-DAG: ![[HOISTED]] = !{![[OUTER]], ![[A]], ![[B]]}
