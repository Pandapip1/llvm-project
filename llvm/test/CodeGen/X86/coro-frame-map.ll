; RUN: llc -mtriple=x86_64-unknown-linux-gnu < %s | FileCheck %s --check-prefixes=CHECK,ELF
; RUN: llc -mtriple=x86_64-pc-windows-msvc < %s | FileCheck %s --check-prefixes=CHECK,COFF
; RUN: llc -mtriple=i686-unknown-linux-gnu < %s | FileCheck %s --check-prefix=ELF32
; RUN: llc -mtriple=x86_64-unknown-linux-gnu -filetype=obj < %s \
; RUN:   | llvm-readobj --sections --relocations - | FileCheck %s --check-prefix=OBJ

$h.resume = comdat any

define internal fastcc void @f.resume(ptr %frame) !coro.frame.map !0 {
  ret void
}

define internal fastcc void @f.destroy(ptr %frame) {
  ret void
}

define internal fastcc void @g.resume(ptr %frame) !coro.frame.map !4 {
  ret void
}

define internal fastcc void @g.destroy(ptr %frame) {
  ret void
}

define linkonce_odr void @h.resume(ptr %frame) comdat !coro.frame.map !5 {
  ret void
}

define linkonce_odr void @h.destroy(ptr %frame) comdat($h.resume) {
  ret void
}

!0 = !{ptr @f.destroy, i64 48, i64 8, i64 40, i64 1, i64 16, !1, !3}
!1 = !{i32 10, !2, !{i64 32, i32 1, i64 8}}
!2 = !{i64 24, i32 1, i64 8}
!3 = !{null}
!4 = !{ptr @g.destroy, i64 24, i64 8, i64 16, i64 1, null, !{i32 0, !{i64 8, i32 2, i64 8}}}
!5 = !{ptr @h.destroy, i64 24, i64 8, i64 16, i64 1, null, !{null}}

; Each resume function gets its own section: a header for one coroutine,
; then its record.
; ELF:        .section llvm_coroframemaps,"awo",@progbits,f.resume
; COFF:       .section .crfmap,"dr"
; CHECK-NEXT: .p2align 3
; CHECK-NEXT: .byte 1
; CHECK-NEXT: .byte 0
; CHECK-NEXT: .short 0
; CHECK-NEXT: .long 1
; CHECK-NEXT: .quad f.resume
; CHECK-NEXT: .quad f.destroy
; CHECK-NEXT: .long 48
; CHECK-NEXT: .long 8
; CHECK-NEXT: .long 40
; CHECK-NEXT: .byte 1
; CHECK-NEXT: .byte 0
; CHECK-NEXT: .short 2
; CHECK-NEXT: .long 16
; CHECK-NEXT: .long 0
; CHECK-NEXT: .short 2
; CHECK-NEXT: .short 0
; CHECK-NEXT: .long 10
; CHECK-NEXT: .long 24
; CHECK-NEXT: .short 1
; CHECK-NEXT: .short 8
; CHECK-NEXT: .long 32
; CHECK-NEXT: .short 1
; CHECK-NEXT: .short 8
; CHECK-NEXT: .short 0
; CHECK-NEXT: .short 0
; CHECK-NEXT: .long 4294967295

; ELF:        .section llvm_coroframemaps,"awo",@progbits,g.resume
; COFF:       .section .crfmap,"dr"
; CHECK-NEXT: .p2align 3
; CHECK-NEXT: .byte 1
; CHECK-NEXT: .byte 0
; CHECK-NEXT: .short 0
; CHECK-NEXT: .long 1
; CHECK-NEXT: .quad g.resume
; CHECK-NEXT: .quad g.destroy
; CHECK-NEXT: .long 24
; CHECK-NEXT: .long 8
; CHECK-NEXT: .long 16
; CHECK-NEXT: .byte 1
; CHECK-NEXT: .byte 0
; CHECK-NEXT: .short 1
; CHECK-NEXT: .long 4294967295
; CHECK-NEXT: .long 0
; CHECK-NEXT: .short 1
; CHECK-NEXT: .short 0
; CHECK-NEXT: .long 0
; CHECK-NEXT: .long 8
; CHECK-NEXT: .short 2
; CHECK-NEXT: .short 8

; The frame map of a function in a COMDAT is in the same group, or on COFF
; associated with the function.
; ELF:        .section llvm_coroframemaps,"awoG",@progbits,h.resume,h.resume,comdat
; COFF:       .section .crfmap,"dr",associative,h.resume
; CHECK-NEXT: .p2align 3
; CHECK-NEXT: .byte 1
; CHECK-NEXT: .byte 0
; CHECK-NEXT: .short 0
; CHECK-NEXT: .long 1
; CHECK-NEXT: .quad h.resume
; CHECK-NEXT: .quad h.destroy

; ELF32:      .section llvm_coroframemaps,"awo",@progbits,f.resume
; ELF32:      .long f.resume
; ELF32-NEXT: .zero 4
; ELF32-NEXT: .long f.destroy
; ELF32-NEXT: .zero 4

; OBJ:      Name: llvm_coroframemaps
; OBJ-NEXT: Type: SHT_PROGBITS
; OBJ-NEXT: Flags [ (0x83)
; OBJ-NEXT:   SHF_ALLOC (0x2)
; OBJ-NEXT:   SHF_LINK_ORDER (0x80)
; OBJ-NEXT:   SHF_WRITE (0x1)
; OBJ-NEXT: ]
; OBJ:      Size: 80
; OBJ:      Relocations [
; OBJ:        Section ({{[0-9]+}}) .relallvm_coroframemaps {
; OBJ-NEXT:     0x8 R_X86_64_64 .text 0x0
; OBJ-NEXT:     0x10 R_X86_64_64 .text 0x1
; OBJ-NEXT:   }
