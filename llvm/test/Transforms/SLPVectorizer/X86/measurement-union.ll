; RUN: opt -passes=slp-vectorizer -mtriple=x86_64-unknown-linux-gnu -mattr=+sse2 -S %s | FileCheck %s

; CHECK-LABEL: define void @unrolled(
; CHECK: store <4 x i32> {{.*}}, !llvm.measurement ![[R:[0-9]+]]
; CHECK-DAG: ![[R]] = !{![[REC:[0-9]+]]}
; CHECK-DAG: ![[REC]] = !{i128 1, i128 12, !{{[0-9]+}}, ![[SET:[0-9]+]]}
; CHECK-DAG: ![[SET]] = !{!{{[0-9]+}}, !{{[0-9]+}}, !{{[0-9]+}}, !{{[0-9]+}}}

define void @unrolled(ptr noalias %p, ptr noalias %q) {
  %q1 = getelementptr inbounds i32, ptr %q, i64 1
  %q2 = getelementptr inbounds i32, ptr %q, i64 2
  %q3 = getelementptr inbounds i32, ptr %q, i64 3
  %p1 = getelementptr inbounds i32, ptr %p, i64 1
  %p2 = getelementptr inbounds i32, ptr %p, i64 2
  %p3 = getelementptr inbounds i32, ptr %p, i64 3
  %v0 = load i32, ptr %q, align 4, !llvm.measurement !0
  %v1 = load i32, ptr %q1, align 4, !llvm.measurement !10
  %v2 = load i32, ptr %q2, align 4, !llvm.measurement !20
  %v3 = load i32, ptr %q3, align 4, !llvm.measurement !30
  %w0 = add i32 %v0, 1, !llvm.measurement !0
  %w1 = add i32 %v1, 1, !llvm.measurement !10
  %w2 = add i32 %v2, 1, !llvm.measurement !20
  %w3 = add i32 %v3, 1, !llvm.measurement !30
  store i32 %w0, ptr %p, align 4, !llvm.measurement !0
  store i32 %w1, ptr %p1, align 4, !llvm.measurement !10
  store i32 %w2, ptr %p2, align 4, !llvm.measurement !20
  store i32 %w3, ptr %p3, align 4, !llvm.measurement !30
  ret void
}

!0 = !{!1}
!1 = !{i128 1, i128 12, !2, !3}
!2 = !{}
!3 = !{!4}
!4 = !{!5}
!5 = !{i128 12, !6}
!6 = !{i8 1, i32 0}
!10 = !{!11}
!11 = !{i128 1, i128 12, !2, !13}
!13 = !{!14}
!14 = !{!15}
!15 = !{i128 12, !16}
!16 = !{i8 1, i32 1}
!20 = !{!21}
!21 = !{i128 1, i128 12, !2, !23}
!23 = !{!24}
!24 = !{!25}
!25 = !{i128 12, !26}
!26 = !{i8 1, i32 2}
!30 = !{!31}
!31 = !{i128 1, i128 12, !2, !33}
!33 = !{!34}
!34 = !{!35}
!35 = !{i128 12, !36}
!36 = !{i8 1, i32 3}
