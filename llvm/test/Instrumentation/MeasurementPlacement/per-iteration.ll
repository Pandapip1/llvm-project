; RUN: opt -passes=measurement-placement -S %s | FileCheck %s

@acc = global i64 0, align 8

declare void @opaque()

define void @branchy_body(ptr %p, i1 %c) {
; CHECK-LABEL: define void @branchy_body(
; CHECK:       loop:
; CHECK-NEXT:    %i = phi i64
; CHECK-NEXT:    [[OLD:%.*]] = load i64, ptr @acc, align 8
; CHECK-NEXT:    [[NEW:%.*]] = add i64 [[OLD]], 1
; CHECK-NEXT:    store i64 [[NEW]], ptr @acc, align 8
; CHECK:       then:
; CHECK-NEXT:    [[OLD:%.*]] = load i64, ptr @acc, align 8
; CHECK-NEXT:    [[NEW:%.*]] = add i64 [[OLD]], 2
; CHECK-NEXT:    store i64 [[NEW]], ptr @acc, align 8
; CHECK:       latch:
; CHECK-NEXT:    [[OLD:%.*]] = load i64, ptr @acc, align 8
; CHECK-NEXT:    [[NEW:%.*]] = add i64 [[OLD]], 3
; CHECK-NEXT:    store i64 [[NEW]], ptr @acc, align 8
entry:
  br label %loop
loop:
  %i = phi i64 [ 0, %entry ], [ %i.next, %latch ]
  br i1 %c, label %then, label %latch, !measurement.block_cost !1
then:
  store i32 1, ptr %p, align 4
  br label %latch, !measurement.block_cost !2
latch:
  %i.next = add nuw nsw i64 %i, 1
  %done = icmp eq i64 %i.next, 8
  br i1 %done, label %exit, label %loop, !measurement.block_cost !3
exit:
  ret void
}

define void @unknown_trips(ptr %p) {
; CHECK-LABEL: define void @unknown_trips(
; CHECK:       loop:
; CHECK-NEXT:    [[OLD:%.*]] = load i64, ptr @acc, align 8
; CHECK-NEXT:    [[NEW:%.*]] = add i64 [[OLD]], 3
; CHECK-NEXT:    store i64 [[NEW]], ptr @acc, align 8
entry:
  br label %loop
loop:
  %v = load volatile i32, ptr %p, align 4
  %done = icmp eq i32 %v, 0
  br i1 %done, label %exit, label %loop, !measurement.block_cost !3
exit:
  ret void
}

define void @call_may_not_return(i64 %n) {
; CHECK-LABEL: define void @call_may_not_return(
; CHECK:       loop:
; CHECK-NEXT:    %i = phi i64
; CHECK-NEXT:    [[OLD:%.*]] = load i64, ptr @acc, align 8
; CHECK-NEXT:    [[NEW:%.*]] = add i64 [[OLD]], 3
; CHECK-NEXT:    store i64 [[NEW]], ptr @acc, align 8
; CHECK-NEXT:    call void @opaque()
entry:
  br label %loop
loop:
  %i = phi i64 [ 0, %entry ], [ %i.next, %loop ]
  call void @opaque()
  %i.next = add nuw i64 %i, 1
  %done = icmp eq i64 %i.next, %n
  br i1 %done, label %exit, label %loop, !measurement.block_cost !3
exit:
  ret void
}

define void @early_exit(ptr %p) {
; CHECK-LABEL: define void @early_exit(
; CHECK:       loop:
; CHECK-NEXT:    %i = phi i64
; CHECK-NEXT:    [[OLD:%.*]] = load i64, ptr @acc, align 8
; CHECK-NEXT:    [[NEW:%.*]] = add i64 [[OLD]], 1
; CHECK-NEXT:    store i64 [[NEW]], ptr @acc, align 8
; CHECK:       latch:
; CHECK-NEXT:    [[OLD:%.*]] = load i64, ptr @acc, align 8
; CHECK-NEXT:    [[NEW:%.*]] = add i64 [[OLD]], 3
; CHECK-NEXT:    store i64 [[NEW]], ptr @acc, align 8
entry:
  br label %loop
loop:
  %i = phi i64 [ 0, %entry ], [ %i.next, %latch ]
  %gep = getelementptr i32, ptr %p, i64 %i
  %v = load i32, ptr %gep, align 4
  %found = icmp eq i32 %v, 0
  br i1 %found, label %exit, label %latch, !measurement.block_cost !1
latch:
  %i.next = add nuw nsw i64 %i, 1
  %done = icmp eq i64 %i.next, 8
  br i1 %done, label %exit, label %loop, !measurement.block_cost !3
exit:
  ret void
}

!1 = !{ptr @acc, i64 1}
!2 = !{ptr @acc, i64 2}
!3 = !{ptr @acc, i64 3}
