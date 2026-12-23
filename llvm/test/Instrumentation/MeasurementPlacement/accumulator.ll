; RUN: opt -passes=measurement-placement -S %s | FileCheck %s

@tls = thread_local global <{ [8 x i8] }> zeroinitializer, align 8

define void @thread_local_accumulator() {
; CHECK-LABEL: define void @thread_local_accumulator(
; CHECK-NEXT:    [[PTR:%.*]] = call {{.*}}ptr @llvm.threadlocal.address.p0(ptr {{.*}}@tls)
; CHECK-NEXT:    [[OLD:%.*]] = load i64, ptr [[PTR]], align 8
; CHECK-NEXT:    [[NEW:%.*]] = add i64 [[OLD]], 7
; CHECK-NEXT:    store i64 [[NEW]], ptr [[PTR]], align 8
; CHECK-NEXT:    ret void
  ret void, !measurement.block_cost !0
}

!0 = !{ptr @tls, i64 7}
