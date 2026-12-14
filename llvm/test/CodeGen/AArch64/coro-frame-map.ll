; RUN: llc -mtriple=arm64-apple-macosx < %s | FileCheck %s --check-prefix=MACHO
; RUN: llc -mtriple=aarch64-unknown-linux-gnu < %s | FileCheck %s --check-prefix=ELF

define internal void @f.resume(ptr %frame) !coro.frame.map !0 {
  ret void
}

define internal void @f.destroy(ptr %frame) {
  ret void
}

!0 = !{ptr @f.destroy, i64 32, i64 8, i64 24, i64 1, null, !{i32 3, !{i64 16, i32 1, i64 8}}}

; MACHO:      .section __LLVM,__coroframemap,regular,no_dead_strip
; MACHO-NEXT: .p2align 3
; MACHO-NEXT: .byte 1
; MACHO-NEXT: .byte 0
; MACHO-NEXT: .short 0
; MACHO-NEXT: .long 1
; MACHO-NEXT: .quad _f.resume
; MACHO-NEXT: .quad _f.destroy
; MACHO-NEXT: .long 32
; MACHO-NEXT: .long 8
; MACHO-NEXT: .long 24
; MACHO-NEXT: .byte 1
; MACHO-NEXT: .byte 0
; MACHO-NEXT: .short 1
; MACHO-NEXT: .long 4294967295
; MACHO-NEXT: .long 0
; MACHO-NEXT: .short 1
; MACHO-NEXT: .short 0
; MACHO-NEXT: .long 3
; MACHO-NEXT: .long 16
; MACHO-NEXT: .short 1
; MACHO-NEXT: .short 8

; ELF:      .section llvm_coroframemaps,"awo",@progbits,f.resume
; ELF:      .xword f.resume
; ELF-NEXT: .xword f.destroy
