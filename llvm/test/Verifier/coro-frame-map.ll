; RUN: not llvm-as -disable-output %s 2>&1 | FileCheck %s

declare i8 @llvm.coro.suspend(token, i1)
declare void @g()

; CHECK: "coro-frame-map" must be a comma-separated list of address spaces
define void @bad_attr_empty() "coro-frame-map"="" {
  ret void
}

; CHECK: "coro-frame-map" must be a comma-separated list of address spaces
define void @bad_attr_name() "coro-frame-map"="1,global" {
  ret void
}

define void @bad_bundles() {
; CHECK: coro-suspend-id operand bundle is only allowed on llvm.coro.suspend
  call void @g() ["coro-suspend-id"(i32 1)]
; CHECK: Multiple coro-suspend-id operand bundles
  %a = call i8 @llvm.coro.suspend(token none, i1 false) ["coro-suspend-id"(i32 1), "coro-suspend-id"(i32 2)]
; CHECK: coro-suspend-id bundle operand must be an i32 constant other than -1
  %b = call i8 @llvm.coro.suspend(token none, i1 false) ["coro-suspend-id"(i64 1)]
; CHECK: coro-suspend-id bundle operand must be an i32 constant other than -1
  %c = call i8 @llvm.coro.suspend(token none, i1 false) ["coro-suspend-id"(i32 -1)]
; CHECK: Expected exactly one coro-suspend-id bundle operand
  %d = call i8 @llvm.coro.suspend(token none, i1 false) ["coro-suspend-id"()]
  ret void
}

; CHECK: !coro.frame.map must have at least six operands
define void @bad_map_short() !coro.frame.map !0 {
  ret void
}

; CHECK: !coro.frame.map destroy function must be a function or null
define void @bad_map_destroy() !coro.frame.map !1 {
  ret void
}

; CHECK: !coro.frame.map frame layout operands must be i64 constants
define void @bad_map_layout() !coro.frame.map !2 {
  ret void
}

; CHECK: !coro.frame.map promise offset must be an i64 constant or null
define void @bad_map_promise() !coro.frame.map !3 {
  ret void
}

; CHECK: !coro.frame.map suspend points must be non-empty tuples
define void @bad_map_suspend() !coro.frame.map !4 {
  ret void
}

; CHECK: !coro.frame.map suspend id must be an i32 constant or null
define void @bad_map_suspend_id() !coro.frame.map !5 {
  ret void
}

; CHECK: !coro.frame.map slots must be {i64 offset, i32 address space, i64 size} tuples
define void @bad_map_slot() !coro.frame.map !6 {
  ret void
}

@not_a_function = global i8 0

!0 = !{ptr @g, i64 32, i64 8, i64 16}
!1 = !{ptr @not_a_function, i64 32, i64 8, i64 16, i64 1, null}
!2 = !{ptr @g, i64 32, i32 8, i64 16, i64 1, null}
!3 = !{ptr @g, i64 32, i64 8, i64 16, i64 1, i32 24}
!4 = !{ptr @g, i64 32, i64 8, i64 16, i64 1, null, !{}}
!5 = !{ptr @g, i64 32, i64 8, i64 16, i64 1, null, !{i64 3}}
!6 = !{ptr @g, i64 32, i64 8, i64 16, i64 1, null, !{null, !{i64 24, i64 1, i64 8}}}
