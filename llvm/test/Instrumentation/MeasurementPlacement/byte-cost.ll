; RUN: opt -passes=measurement-placement -S %s | FileCheck %s

target triple = "x86_64-unknown-linux-gnu"

@acc = thread_local global i64 0
@other = thread_local global i64 0

declare void @llvm.memcpy.p0.p0.i64(ptr, ptr, i64, i1)
declare void @llvm.memmove.p0.p0.i32(ptr, ptr, i32, i1)
declare void @llvm.memmove.p0.p0.i64(ptr, ptr, i64, i1)
declare void @llvm.memset.p0.i64(ptr, i8, i64, i1)
declare void @llvm.experimental.memset.pattern.p0.i32.i64(ptr, i32, i64, i1)
declare ptr @memcpy(ptr, ptr, i64)
declare ptr @memmove(ptr, ptr, i64)
declare i32 @memcmp(ptr, ptr, i64)
declare i32 @bcmp(ptr, ptr, i64)
declare ptr @malloc(i64)

define void @intrinsics(ptr %d, ptr %s, i64 %n, i32 %m) {
; CHECK-LABEL: define void @intrinsics(
; CHECK:         [[A:%.*]] = mul i64 %n, 3
; CHECK:         add i64 {{%.*}}, [[A]]
; CHECK:         call void @llvm.memcpy.p0.p0.i64(ptr %d, ptr %s, i64 %n, i1 false){{$}}
; CHECK:         [[M:%.*]] = zext i32 %m to i64
; CHECK:         [[DIR:%.*]] = icmp ult ptr %s, %d
; CHECK:         [[K:%.*]] = select i1 [[DIR]], i64 7, i64 4
; CHECK:         [[B:%.*]] = mul i64 [[M]], [[K]]
; CHECK:         add i64 {{%.*}}, [[B]]
; CHECK:         call void @llvm.memmove.p0.p0.i32(ptr %d, ptr %s, i32 %m, i1 false){{$}}
; CHECK:         [[C:%.*]] = mul i64 %n, 2
; CHECK:         add i64 {{%.*}}, [[C]]
; CHECK:         [[D:%.*]] = mul i64 %n, 5
; CHECK:         add i64 {{%.*}}, [[D]]
; CHECK:         call void @llvm.memset.p0.i64(ptr %d, i8 0, i64 %n, i1 false){{$}}
; CHECK:         [[P:%.*]] = mul i64 %n, 9
; CHECK:         add i64 {{%.*}}, [[P]]
; CHECK:         call void @llvm.experimental.memset.pattern.p0.i32.i64(ptr %d, i32 7, i64 %n, i1 false){{$}}
  call void @llvm.memcpy.p0.p0.i64(ptr %d, ptr %s, i64 %n, i1 false), !measurement.byte_cost !0
  call void @llvm.memmove.p0.p0.i32(ptr %d, ptr %s, i32 %m, i1 false), !measurement.byte_cost !1
  call void @llvm.memset.p0.i64(ptr %d, i8 0, i64 %n, i1 false), !measurement.byte_cost !2
  call void @llvm.experimental.memset.pattern.p0.i32.i64(ptr %d, i32 7, i64 %n, i1 false), !measurement.byte_cost !6
  ret void
}

define i32 @libc(ptr %d, ptr %s, i64 %n) {
; CHECK-LABEL: define i32 @libc(
; CHECK:         mul i64 %n, 3
; CHECK:         call ptr @memcpy(ptr %d, ptr %s, i64 %n){{$}}
; CHECK:         [[LDIR:%.*]] = icmp ult ptr %s, %d
; CHECK:         [[LK:%.*]] = select i1 [[LDIR]], i64 7, i64 4
; CHECK:         mul i64 %n, [[LK]]
; CHECK:         call ptr @memmove(ptr %d, ptr %s, i64 %n){{$}}
; CHECK:         mul i64 %n, 6
; CHECK:         call i32 @memcmp(ptr %d, ptr %s, i64 %n){{$}}
; CHECK:         mul i64 %n, 6
; CHECK:         call i32 @bcmp(ptr %d, ptr %s, i64 %n){{$}}
; CHECK-NOT:     mul
; CHECK:         call ptr @malloc(i64 %n){{$}}
  %p = call ptr @memcpy(ptr %d, ptr %s, i64 %n), !measurement.byte_cost !0
  %q = call ptr @memmove(ptr %d, ptr %s, i64 %n), !measurement.byte_cost !1
  %c = call i32 @memcmp(ptr %d, ptr %s, i64 %n), !measurement.byte_cost !3
  %b = call i32 @bcmp(ptr %d, ptr %s, i64 %n), !measurement.byte_cost !3
  %a = call ptr @malloc(i64 %n)
  %r = add i32 %c, %b
  ret i32 %r
}

define void @zero_cost(ptr %d, ptr %s, i64 %n) {
; CHECK-LABEL: define void @zero_cost(
; CHECK-NOT:     icmp
; CHECK-NOT:     mul
; CHECK:         call void @llvm.memcpy.p0.p0.i64(ptr %d, ptr %s, i64 %n, i1 false){{$}}
; CHECK:         call void @llvm.memmove.p0.p0.i64(ptr %d, ptr %s, i64 %n, i1 false){{$}}
  call void @llvm.memcpy.p0.p0.i64(ptr %d, ptr %s, i64 %n, i1 false), !measurement.byte_cost !4
  call void @llvm.memmove.p0.p0.i64(ptr %d, ptr %s, i64 %n, i1 false), !measurement.byte_cost !5
  ret void
}

; CHECK-NOT: !measurement.byte_cost

!0 = !{ptr @acc, i64 3}
!1 = !{ptr @acc, i64 4, i64 7}
!2 = !{ptr @acc, i64 2, ptr @other, i64 5}
!3 = !{ptr @acc, i64 6}
!4 = !{ptr @acc, i64 0}
!5 = !{ptr @acc, i64 0, i64 0}
!6 = !{ptr @acc, i64 9}
