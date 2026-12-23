; RUN: opt -passes=measurement-placement -S %s | FileCheck %s

@a = global i64 0, align 8
@b = thread_local global i64 0, align 8

define void @two_providers(i1 %c) {
; CHECK-LABEL: define void @two_providers(
; CHECK:       entry:
; CHECK-NEXT:    [[OLD:%.*]] = load i64, ptr @a, align 8
; CHECK-NEXT:    [[NEW:%.*]] = add i64 [[OLD]], 2
; CHECK-NEXT:    store i64 [[NEW]], ptr @a, align 8
; CHECK-NEXT:    [[TLS:%.*]] = call {{.*}}ptr @llvm.threadlocal.address.p0(ptr {{.*}}@b)
; CHECK-NEXT:    [[OLD:%.*]] = load i64, ptr [[TLS]], align 8
; CHECK-NEXT:    [[NEW:%.*]] = add i64 [[OLD]], 7
; CHECK-NEXT:    store i64 [[NEW]], ptr [[TLS]], align 8
; CHECK-NEXT:    br i1 %c, label %then, label %join
; CHECK:       then:
; CHECK-NEXT:    [[TLS:%.*]] = call {{.*}}ptr @llvm.threadlocal.address.p0(ptr {{.*}}@b)
; CHECK-NEXT:    [[OLD:%.*]] = load i64, ptr [[TLS]], align 8
; CHECK-NEXT:    [[NEW:%.*]] = add i64 [[OLD]], 3
; CHECK-NEXT:    store i64 [[NEW]], ptr [[TLS]], align 8
; CHECK-NEXT:    br label %join
; CHECK:       join:
; CHECK-NEXT:    ret void
entry:
  br i1 %c, label %then, label %join, !measurement.block_cost !0
then:
  br label %join, !measurement.block_cost !1
join:
  ret void, !measurement.block_cost !2
}

!0 = !{ptr @a, i64 2, ptr @b, i64 7}
!1 = !{ptr @a, i64 0, ptr @b, i64 3}
!2 = !{ptr @a, i64 0, ptr @b, i64 0}
