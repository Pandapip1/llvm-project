; RUN: opt -passes=loop-vectorize -force-vector-width=4 -force-vector-interleave=1 -enable-epilogue-vectorization -epilogue-vectorization-force-VF=2 -S %s | FileCheck %s

target datalayout = "e-m:e-i64:64-f80:128-n8:16:32:64-S128"
target triple = "x86_64-unknown-linux-gnu"

define void @lanes(ptr noalias %p, ptr noalias %q, i64 %n) {
; CHECK-LABEL: define void @lanes(
; CHECK: store <4 x i32> {{.*}}, !llvm.measurement ![[RV:[0-9]+]]
; CHECK: br i1 {{.*}}, !llvm.loop ![[LV:[0-9]+]]
; CHECK: store <2 x i32> {{.*}}, !llvm.measurement ![[RE:[0-9]+]]
; CHECK: br i1 {{.*}}, !llvm.loop ![[LE:[0-9]+]]
; CHECK: store i32 {{.*}}, !llvm.measurement ![[RS:[0-9]+]]
; CHECK: br i1 {{.*}}, !llvm.loop ![[LS:[0-9]+]]
entry:
  br label %loop

loop:
  %i = phi i64 [ 0, %entry ], [ %i.next, %loop ]
  %src = getelementptr inbounds i32, ptr %q, i64 %i
  %v = load i32, ptr %src, align 4, !llvm.measurement !0
  %w = add i32 %v, 1, !llvm.measurement !0
  %dst = getelementptr inbounds i32, ptr %p, i64 %i
  store i32 %w, ptr %dst, align 4, !llvm.measurement !0
  %i.next = add nuw nsw i64 %i, 1
  %more = icmp ult i64 %i.next, %n
  br i1 %more, label %loop, label %exit, !llvm.loop !7

exit:
  ret void
}

!0 = !{!1}
!1 = !{i128 1, i128 12, !2, !3}
!2 = !{}
!3 = !{!4}
!4 = !{!5}
!5 = !{i128 12, !6}
!6 = distinct !{i8 0}
!7 = distinct !{!7, !8}
!8 = !{!"llvm.loop.measurement", i128 12, !6}

; CHECK-DAG: ![[RV]] = !{![[RECV:[0-9]+]]}
; CHECK-DAG: ![[RECV]] = !{i128 1, i128 12, !{{[0-9]+}}, ![[SETV:[0-9]+]]}
; CHECK-DAG: ![[SETV]] = !{![[PTV:[0-9]+]]}
; CHECK-DAG: ![[PTV]] = !{![[AXV:[0-9]+]]}
; CHECK-DAG: ![[AXV]] = !{i128 12, ![[VIDX:[0-9]+]]}
; CHECK-DAG: ![[VIDX]] = !{i8 2, ![[VMUL:[0-9]+]], ![[LANES:[0-9]+]]}
; CHECK-DAG: ![[VMUL]] = !{i8 3, ![[OV:[0-9]+]], ![[FOUR:[0-9]+]]}
; CHECK-DAG: ![[FOUR]] = !{i8 1, i32 4}
; CHECK-DAG: ![[LANES]] = !{i8 5, ![[FOUR]]}
; CHECK-DAG: ![[OV]] = distinct !{i8 0}
; CHECK-DAG: ![[OPTV:[0-9]+]] = !{!"llvm.loop.measurement", i128 12, ![[OV]]}
; CHECK-DAG: ![[LV]] = distinct !{![[LV]],{{.*}} ![[OPTV]]{{[,}]}}
; CHECK-DAG: ![[RE]] = !{![[RECE:[0-9]+]]}
; CHECK-DAG: ![[RECE]] = !{i128 1, i128 12, !{{[0-9]+}}, ![[SETE:[0-9]+]]}
; CHECK-DAG: ![[SETE]] = !{![[PTE:[0-9]+]]}
; CHECK-DAG: ![[PTE]] = !{![[AXE:[0-9]+]]}
; CHECK-DAG: ![[AXE]] = !{i128 12, ![[EIDX:[0-9]+]]}
; CHECK-DAG: ![[EIDX]] = !{i8 2, ![[OFFE:[0-9]+]], ![[EIN:[0-9]+]]}
; CHECK-DAG: ![[OFFE]] = distinct !{i8 4}
; CHECK-DAG: ![[EIN]] = !{i8 2, ![[EMUL:[0-9]+]], ![[LANES2:[0-9]+]]}
; CHECK-DAG: ![[EMUL]] = !{i8 3, ![[OVE:[0-9]+]], ![[TWO:[0-9]+]]}
; CHECK-DAG: ![[TWO]] = !{i8 1, i32 2}
; CHECK-DAG: ![[LANES2]] = !{i8 5, ![[TWO]]}
; CHECK-DAG: ![[OVE]] = distinct !{i8 0}
; CHECK-DAG: ![[OPTE:[0-9]+]] = !{!"llvm.loop.measurement", i128 12, ![[OVE]]}
; CHECK-DAG: ![[LE]] = distinct !{![[LE]],{{.*}} ![[OPTE]]{{[,}]}}
; CHECK-DAG: ![[RS]] = !{![[RECS:[0-9]+]]}
; CHECK-DAG: ![[RECS]] = !{i128 1, i128 12, !{{[0-9]+}}, ![[SETS:[0-9]+]]}
; CHECK-DAG: ![[SETS]] = !{![[PTS:[0-9]+]]}
; CHECK-DAG: ![[PTS]] = !{![[AXS:[0-9]+]]}
; CHECK-DAG: ![[AXS]] = !{i128 12, ![[SIDX:[0-9]+]]}
; CHECK-DAG: ![[SIDX]] = !{i8 2, ![[OFF:[0-9]+]], ![[ORD:[0-9]+]]}
; CHECK-DAG: ![[OFF]] = distinct !{i8 4}
; CHECK-DAG: ![[ORD]] = distinct !{i8 0}
; CHECK-DAG: ![[OPTS:[0-9]+]] = !{!"llvm.loop.measurement", i128 12, ![[ORD]]}
; CHECK-DAG: ![[LS]] = distinct !{![[LS]],{{.*}} ![[OPTS]]{{[,}]}}
