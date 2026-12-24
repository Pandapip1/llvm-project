target datalayout = "e-m:e-p270:32:32-p271:32:32-p272:64:64-i64:64-i128:128-f80:128-n8:16:32:64-S128"
target triple = "x86_64-unknown-linux-gnu"

define i32 @frozen() {
  %a = add i32 1, 1
  %h = call i32 @helper()
  %r = add i32 %a, %h
  ret i32 %r
}

declare i32 @helper()

!llvm.module.flags = !{!0}
!0 = !{i32 7, !"pre-optimized", i32 1}
