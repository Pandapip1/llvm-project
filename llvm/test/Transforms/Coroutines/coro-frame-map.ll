; Check the frame map that CoroSplit records for coroutines with the
; "coro-frame-map" attribute.
; RUN: opt < %s -passes='cgscc(coro-split),simplifycfg,early-cse' -S | FileCheck %s

; %a is live across the first two suspend points, %b, %pair and %vec only
; across the second. %c and %u are spilled but not tracked. Nothing is live
; across the final suspend point, which has no suspend id.
define ptr @f(ptr addrspace(1) %a, i64 %c, ptr addrspace(2) %u) presplitcoroutine "coro-frame-map"="1" {
entry:
  %promise = alloca ptr addrspace(1)
  %id = call token @llvm.coro.id(i32 0, ptr %promise, ptr @f, ptr null)
  %size = call i32 @llvm.coro.size.i32()
  %alloc = call ptr @malloc(i32 %size)
  %hdl = call ptr @llvm.coro.begin(token %id, ptr %alloc)
  %s0 = call i8 @llvm.coro.suspend(token none, i1 false) ["coro-suspend-id"(i32 10)]
  switch i8 %s0, label %suspend [i8 0, label %resume0
                                 i8 1, label %cleanup]
resume0:
  %b = call ptr addrspace(1) @make()
  %pair = call { i64, ptr addrspace(1) } @make.pair()
  %vec = call <2 x ptr addrspace(1)> @make.vec()
  %s1 = call i8 @llvm.coro.suspend(token none, i1 false) ["coro-suspend-id"(i32 20)]
  switch i8 %s1, label %suspend [i8 0, label %resume1
                                 i8 1, label %cleanup]
resume1:
  call void @use(ptr addrspace(1) %a)
  call void @use(ptr addrspace(1) %b)
  call void @use.pair({ i64, ptr addrspace(1) } %pair)
  call void @use.vec(<2 x ptr addrspace(1)> %vec)
  call void @use.i64(i64 %c)
  call void @use.as2(ptr addrspace(2) %u)
  %s2 = call i8 @llvm.coro.suspend(token none, i1 true)
  switch i8 %s2, label %suspend [i8 0, label %unreach
                                 i8 1, label %cleanup]
cleanup:
  %mem = call ptr @llvm.coro.free(token %id, ptr %hdl)
  call void @free(ptr %mem)
  br label %suspend
suspend:
  call void @llvm.coro.end(ptr %hdl, i1 false, token none)
  ret ptr %hdl
unreach:
  unreachable
}

; Every listed address space is tracked.
define ptr @g(ptr addrspace(1) %a, ptr addrspace(2) %u, ptr addrspace(3) %w) presplitcoroutine "coro-frame-map"="1,2" {
entry:
  %id = call token @llvm.coro.id(i32 0, ptr null, ptr @g, ptr null)
  %size = call i32 @llvm.coro.size.i32()
  %alloc = call ptr @malloc(i32 %size)
  %hdl = call ptr @llvm.coro.begin(token %id, ptr %alloc)
  %s0 = call i8 @llvm.coro.suspend(token none, i1 false) ["coro-suspend-id"(i32 0)]
  switch i8 %s0, label %suspend [i8 0, label %resume
                                 i8 1, label %cleanup]
resume:
  call void @use(ptr addrspace(1) %a)
  call void @use.as2(ptr addrspace(2) %u)
  call void @use.as3(ptr addrspace(3) %w)
  br label %cleanup
cleanup:
  %mem = call ptr @llvm.coro.free(token %id, ptr %hdl)
  call void @free(ptr %mem)
  br label %suspend
suspend:
  call void @llvm.coro.end(ptr %hdl, i1 false, token none)
  ret ptr %hdl
}

; Without the attribute there is no frame map.
define ptr @h(ptr addrspace(1) %a) presplitcoroutine {
entry:
  %id = call token @llvm.coro.id(i32 0, ptr null, ptr @h, ptr null)
  %size = call i32 @llvm.coro.size.i32()
  %alloc = call ptr @malloc(i32 %size)
  %hdl = call ptr @llvm.coro.begin(token %id, ptr %alloc)
  %s0 = call i8 @llvm.coro.suspend(token none, i1 false)
  switch i8 %s0, label %suspend [i8 0, label %resume
                                 i8 1, label %cleanup]
resume:
  call void @use(ptr addrspace(1) %a)
  br label %cleanup
cleanup:
  %mem = call ptr @llvm.coro.free(token %id, ptr %hdl)
  call void @free(ptr %mem)
  br label %suspend
suspend:
  call void @llvm.coro.end(ptr %hdl, i1 false, token none)
  ret ptr %hdl
}

declare ptr @llvm.coro.free(token, ptr)
declare i32 @llvm.coro.size.i32()
declare i8 @llvm.coro.suspend(token, i1)
declare token @llvm.coro.id(i32, ptr, ptr, ptr)
declare ptr @llvm.coro.begin(token, ptr)
declare void @llvm.coro.end(ptr, i1, token)

declare noalias ptr @malloc(i32)
declare void @free(ptr)
declare ptr addrspace(1) @make()
declare { i64, ptr addrspace(1) } @make.pair()
declare <2 x ptr addrspace(1)> @make.vec()
declare void @use(ptr addrspace(1))
declare void @use.pair({ i64, ptr addrspace(1) })
declare void @use.vec(<2 x ptr addrspace(1)>)
declare void @use.i64(i64)
declare void @use.as2(ptr addrspace(2))
declare void @use.as3(ptr addrspace(3))

; CHECK-LABEL: define internal void @f.resume(
; CHECK-SAME:    !coro.frame.map [[F_MAP:![0-9]+]] {
; CHECK-LABEL: define internal void @f.destroy(
; CHECK-NOT:     !coro.frame.map
; CHECK-SAME:    {
; CHECK-LABEL: define internal void @g.resume(
; CHECK-SAME:    !coro.frame.map [[G_MAP:![0-9]+]] {
; CHECK-LABEL: define internal void @h.resume(
; CHECK-NOT:     !coro.frame.map
; CHECK-SAME:    {

; CHECK-DAG: [[F_MAP]] = !{ptr @f.destroy, i64 96, i64 16, i64 88, i64 1, i64 16, [[F_S0:![0-9]+]], [[F_S1:![0-9]+]], [[F_S2:![0-9]+]]}
; CHECK-DAG: [[F_S0]] = !{i32 10, [[A:![0-9]+]]}
; CHECK-DAG: [[F_S1]] = !{i32 20, [[PAIR:![0-9]+]], [[A]], [[VEC0:![0-9]+]], [[VEC1:![0-9]+]], [[B:![0-9]+]]}
; CHECK-DAG: [[F_S2]] = !{null}
; CHECK-DAG: [[A]] = !{i64 40, i32 1, i64 8}
; CHECK-DAG: [[PAIR]] = !{i64 32, i32 1, i64 8}
; CHECK-DAG: [[VEC0]] = !{i64 48, i32 1, i64 8}
; CHECK-DAG: [[VEC1]] = !{i64 56, i32 1, i64 8}
; CHECK-DAG: [[B]] = !{i64 72, i32 1, i64 8}
; CHECK-DAG: [[G_MAP]] = !{ptr @g.destroy, i64 48, i64 8, i64 40, i64 1, null, [[G_S0:![0-9]+]]}
; CHECK-DAG: [[G_S0]] = !{i32 0, [[G_A:![0-9]+]], [[G_U:![0-9]+]]}
; CHECK-DAG: [[G_A]] = !{i64 16, i32 1, i64 8}
; CHECK-DAG: [[G_U]] = !{i64 24, i32 2, i64 8}
