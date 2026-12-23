; RUN: opt -passes=measurement-placement -S %s | FileCheck %s
; RUN: opt -passes=measurement-placement -S %s | FileCheck %s --check-prefix=CONSUMED

@acc = global i64 0, align 8

declare void @abort() noreturn

define i32 @diamond(i1 %c) {
; CHECK-LABEL: define i32 @diamond(
; CHECK:       entry:
; CHECK-NEXT:    [[OLD:%.*]] = load i64, ptr @acc, align 8
; CHECK-NEXT:    [[NEW:%.*]] = add i64 [[OLD]], 2
; CHECK-NEXT:    store i64 [[NEW]], ptr @acc, align 8
; CHECK-NEXT:    br i1 %c, label %then, label %else
; CHECK:       then:
; CHECK-NEXT:    [[OLD:%.*]] = load i64, ptr @acc, align 8
; CHECK-NEXT:    [[NEW:%.*]] = add i64 [[OLD]], 3
; CHECK-NEXT:    store i64 [[NEW]], ptr @acc, align 8
; CHECK-NEXT:    br label %join
; CHECK:       else:
; CHECK-NEXT:    br label %join
; CHECK:       join:
; CHECK-NEXT:    %r = phi i32 [ 1, %then ], [ 2, %else ]
; CHECK-NEXT:    [[OLD:%.*]] = load i64, ptr @acc, align 8
; CHECK-NEXT:    [[NEW:%.*]] = add i64 [[OLD]], 4
; CHECK-NEXT:    store i64 [[NEW]], ptr @acc, align 8
; CHECK-NEXT:    ret i32 %r
entry:
  br i1 %c, label %then, label %else, !measurement.block_cost !2
then:
  br label %join, !measurement.block_cost !3
else:
  br label %join, !measurement.block_cost !0
join:
  %r = phi i32 [ 1, %then ], [ 2, %else ]
  ret i32 %r, !measurement.block_cost !4
}

define void @unpriced() {
; CHECK-LABEL: define void @unpriced(
; CHECK-NEXT:    ret void
  ret void
}

define void @noreturn() {
; CHECK-LABEL: define void @noreturn(
; CHECK-NEXT:    [[OLD:%.*]] = load i64, ptr @acc, align 8
; CHECK-NEXT:    [[NEW:%.*]] = add i64 [[OLD]], 5
; CHECK-NEXT:    store i64 [[NEW]], ptr @acc, align 8
; CHECK-NEXT:    call void @abort()
; CHECK-NEXT:    unreachable
  call void @abort()
  unreachable, !measurement.block_cost !5
}

; CONSUMED-NOT: !measurement.block_cost

!0 = !{ptr @acc, i64 0}
!2 = !{ptr @acc, i64 2}
!3 = !{ptr @acc, i64 3}
!4 = !{ptr @acc, i64 4}
!5 = !{ptr @acc, i64 5}
