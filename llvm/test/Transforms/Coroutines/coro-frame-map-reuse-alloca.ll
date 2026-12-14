; Check that a frame slot shared by allocas with disjoint lifetimes is recorded
; only at the suspend points where the alloca holding a tracked pointer is
; alive.
; RUN: opt < %s -passes='cgscc(coro-split<reuse-storage>),simplifycfg,early-cse' -S | FileCheck %s

define ptr @f(i1 %cond) presplitcoroutine "coro-frame-map"="1" {
entry:
  %tracked = alloca ptr addrspace(1), align 8
  %untracked = alloca i64, align 8
  %pair = alloca { ptr addrspace(1), i64, [2 x ptr addrspace(1)] }, align 8
  %id = call token @llvm.coro.id(i32 0, ptr null, ptr @f, ptr null)
  %size = call i32 @llvm.coro.size.i32()
  %alloc = call ptr @malloc(i32 %size)
  %hdl = call ptr @llvm.coro.begin(token %id, ptr %alloc)
  call void @consume(ptr %pair)
  br i1 %cond, label %then, label %else

then:
  call void @llvm.lifetime.start.p0(ptr %tracked)
  call void @consume(ptr %tracked)
  %s0 = call i8 @llvm.coro.suspend(token none, i1 false) ["coro-suspend-id"(i32 1)]
  switch i8 %s0, label %coro.ret [i8 0, label %resume0
                                  i8 1, label %cleanup0]

resume0:
  call void @consume(ptr %tracked)
  br label %cleanup0

cleanup0:
  call void @llvm.lifetime.end.p0(ptr %tracked)
  br label %cleanup

else:
  call void @llvm.lifetime.start.p0(ptr %untracked)
  call void @consume(ptr %untracked)
  %s1 = call i8 @llvm.coro.suspend(token none, i1 false) ["coro-suspend-id"(i32 2)]
  switch i8 %s1, label %coro.ret [i8 0, label %resume1
                                  i8 1, label %cleanup1]

resume1:
  call void @consume(ptr %untracked)
  br label %cleanup1

cleanup1:
  call void @llvm.lifetime.end.p0(ptr %untracked)
  br label %cleanup

cleanup:
  call void @consume(ptr %pair)
  %mem = call ptr @llvm.coro.free(token %id, ptr %hdl)
  call void @free(ptr %mem)
  br label %coro.ret

coro.ret:
  call void @llvm.coro.end(ptr %hdl, i1 false, token none)
  ret ptr %hdl
}

declare void @consume(ptr)
declare ptr @llvm.coro.free(token, ptr)
declare i32 @llvm.coro.size.i32()
declare i8 @llvm.coro.suspend(token, i1)
declare token @llvm.coro.id(i32, ptr, ptr, ptr)
declare ptr @llvm.coro.begin(token, ptr)
declare void @llvm.coro.end(ptr, i1, token)
declare void @llvm.lifetime.start.p0(ptr)
declare void @llvm.lifetime.end.p0(ptr)

declare noalias ptr @malloc(i32)
declare void @free(ptr)

; %tracked and %untracked share the slot at offset 48. %pair has no lifetime
; markers, so its tracked pointers at 16, 32 and 40 are live everywhere.
; CHECK-LABEL: define internal void @f.resume(
; CHECK-SAME:    !coro.frame.map [[MAP:![0-9]+]] {
; CHECK-DAG: [[MAP]] = !{ptr @f.destroy, i64 64, i64 8, i64 56, i64 1, null, [[S0:![0-9]+]], [[S1:![0-9]+]]}
; CHECK-DAG: [[S0]] = !{i32 1, [[P0:![0-9]+]], [[P2:![0-9]+]], [[P3:![0-9]+]], [[T:![0-9]+]]}
; CHECK-DAG: [[S1]] = !{i32 2, [[P0]], [[P2]], [[P3]]}
; CHECK-DAG: [[P0]] = !{i64 16, i32 1, i64 8}
; CHECK-DAG: [[P2]] = !{i64 32, i32 1, i64 8}
; CHECK-DAG: [[P3]] = !{i64 40, i32 1, i64 8}
; CHECK-DAG: [[T]] = !{i64 48, i32 1, i64 8}
