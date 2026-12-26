; RUN: opt -passes=load-store-vectorizer -mtriple=x86_64-unknown-linux-gnu -S %s | FileCheck %s

; CHECK-LABEL: define i32 @pair(
; CHECK: load <2 x i32>, ptr {{.*}}, !llvm.measurement ![[R:[0-9]+]]
; CHECK-DAG: ![[R]] = !{![[REC:[0-9]+]]}
; CHECK-DAG: ![[REC]] = !{i128 1, i128 12, !{{[0-9]+}}, ![[SET:[0-9]+]]}
; CHECK-DAG: ![[SET]] = !{!{{[0-9]+}}, !{{[0-9]+}}}

define i32 @pair(ptr noalias %q) {
  %q1 = getelementptr inbounds i32, ptr %q, i64 1
  %v0 = load i32, ptr %q, align 8, !llvm.measurement !0
  %v1 = load i32, ptr %q1, align 4, !llvm.measurement !10
  %s = add i32 %v0, %v1
  ret i32 %s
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
