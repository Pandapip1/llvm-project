; RUN: opt -passes=measurement-placement -S %s | FileCheck %s

@acc = global i64 0, align 8

define void @constant_trips(ptr %p) {
; CHECK-LABEL: define void @constant_trips(
; CHECK:       entry:
; CHECK-NEXT:    [[OLD:%.*]] = load i64, ptr @acc, align 8
; CHECK-NEXT:    [[NEW:%.*]] = add i64 [[OLD]], 1
; CHECK-NEXT:    store i64 [[NEW]], ptr @acc, align 8
; CHECK-NEXT:    [[OLD:%.*]] = load i64, ptr @acc, align 8
; CHECK-NEXT:    [[NEW:%.*]] = add i64 [[OLD]], 24
; CHECK-NEXT:    store i64 [[NEW]], ptr @acc, align 8
; CHECK-NEXT:    br label %loop
; CHECK:       loop:
; CHECK-NOT:     @acc
; CHECK:       exit:
entry:
  br label %loop, !measurement.block_cost !1
loop:
  %i = phi i64 [ 0, %entry ], [ %i.next, %loop ]
  %gep = getelementptr i32, ptr %p, i64 %i
  store i32 0, ptr %gep, align 4
  %i.next = add nuw nsw i64 %i, 1
  %done = icmp eq i64 %i.next, 8
  br i1 %done, label %exit, label %loop, !measurement.block_cost !3
exit:
  ret void
}

define void @runtime_trips(ptr %p, i64 %n) {
; CHECK-LABEL: define void @runtime_trips(
; CHECK:       ph:
; CHECK-NEXT:    [[K:%.*]] = mul{{.*}} i64 {{%n, 3|3, %n}}
; CHECK-NEXT:    [[OLD:%.*]] = load i64, ptr @acc, align 8
; CHECK-NEXT:    [[NEW:%.*]] = add i64 [[OLD]], [[K]]
; CHECK-NEXT:    store i64 [[NEW]], ptr @acc, align 8
; CHECK-NEXT:    br label %loop
; CHECK:       loop:
; CHECK-NOT:     @acc
; CHECK:       exit:
entry:
  %empty = icmp eq i64 %n, 0
  br i1 %empty, label %exit, label %ph
ph:
  br label %loop
loop:
  %i = phi i64 [ 0, %ph ], [ %i.next, %loop ]
  %gep = getelementptr i32, ptr %p, i64 %i
  store i32 0, ptr %gep, align 4
  %i.next = add nuw i64 %i, 1
  %done = icmp eq i64 %i.next, %n
  br i1 %done, label %exit, label %loop, !measurement.block_cost !3
exit:
  ret void
}

define void @two_block_body(ptr %p) {
; CHECK-LABEL: define void @two_block_body(
; CHECK:       entry:
; CHECK-NEXT:    [[OLD:%.*]] = load i64, ptr @acc, align 8
; CHECK-NEXT:    [[NEW:%.*]] = add i64 [[OLD]], 40
; CHECK-NEXT:    store i64 [[NEW]], ptr @acc, align 8
; CHECK-NEXT:    br label %loop
; CHECK:       loop:
; CHECK-NOT:     @acc
; CHECK:       exit:
entry:
  br label %loop
loop:
  %i = phi i64 [ 0, %entry ], [ %i.next, %latch ]
  %gep = getelementptr i32, ptr %p, i64 %i
  store i32 0, ptr %gep, align 4
  br label %latch, !measurement.block_cost !1
latch:
  %i.next = add nuw nsw i64 %i, 1
  %done = icmp eq i64 %i.next, 10
  br i1 %done, label %exit, label %loop, !measurement.block_cost !3
exit:
  ret void
}

define void @nested(ptr %p, i64 %n) {
; CHECK-LABEL: define void @nested(
; CHECK:       outer:
; CHECK-NEXT:    %j = phi i64
; CHECK-NEXT:    [[OLD:%.*]] = load i64, ptr @acc, align 8
; CHECK-NEXT:    [[NEW:%.*]] = add i64 [[OLD]], 1
; CHECK-NEXT:    store i64 [[NEW]], ptr @acc, align 8
; CHECK-NEXT:    [[OLD:%.*]] = load i64, ptr @acc, align 8
; CHECK-NEXT:    [[NEW:%.*]] = add i64 [[OLD]], 12
; CHECK-NEXT:    store i64 [[NEW]], ptr @acc, align 8
; CHECK-NEXT:    br label %inner
; CHECK:       inner:
; CHECK-NOT:     @acc
; CHECK:       outer.latch:
; CHECK-NEXT:    [[OLD:%.*]] = load i64, ptr @acc, align 8
; CHECK-NEXT:    [[NEW:%.*]] = add i64 [[OLD]], 2
; CHECK-NEXT:    store i64 [[NEW]], ptr @acc, align 8
entry:
  br label %outer
outer:
  %j = phi i64 [ 0, %entry ], [ %j.next, %outer.latch ]
  br label %inner, !measurement.block_cost !1
inner:
  %i = phi i64 [ 0, %outer ], [ %i.next, %inner ]
  store i32 0, ptr %p, align 4
  %i.next = add nuw nsw i64 %i, 1
  %done = icmp eq i64 %i.next, 4
  br i1 %done, label %outer.latch, label %inner, !measurement.block_cost !3
outer.latch:
  %j.next = add nuw i64 %j, 1
  %outer.done = icmp eq i64 %j.next, %n
  br i1 %outer.done, label %exit, label %outer, !measurement.block_cost !2
exit:
  ret void
}

!1 = !{ptr @acc, i64 1}
!2 = !{ptr @acc, i64 2}
!3 = !{ptr @acc, i64 3}
