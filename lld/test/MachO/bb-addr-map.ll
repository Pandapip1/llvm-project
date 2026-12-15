; REQUIRES: x86, aarch64, llvm-64-bits
; RUN: llc -mtriple=x86_64-apple-macos -basic-block-address-map -pgo-analysis-map=bb-freq -filetype=obj %s -o %t.o
; RUN: llvm-readobj --relocations %t.o | FileCheck %s --check-prefix=X86
; RUN: llvm-readobj --bb-addr-map %t.o | FileCheck %s --check-prefixes=OBJ,BOTH
; RUN: %lld -dead_strip -fixup_chains %t.o -o %t
; RUN: llvm-readobj --bb-addr-map %t | FileCheck %s --check-prefix=BOTH --implicit-check-not=_unused --implicit-check-not='Function {'

; RUN: llc -mtriple=arm64-apple-macos -basic-block-address-map -pgo-analysis-map=bb-freq -filetype=obj %s -o %t.arm64.o
; RUN: llvm-readobj --relocations %t.arm64.o | FileCheck %s --check-prefix=ARM64
; RUN: llvm-readobj --bb-addr-map %t.arm64.o | FileCheck %s --check-prefixes=OBJ,BOTH
; RUN: %lld -arch arm64 -dead_strip -fixup_chains %t.arm64.o -o %t.arm64
; RUN: llvm-readobj --bb-addr-map %t.arm64 | FileCheck %s --check-prefix=BOTH --implicit-check-not=_unused --implicit-check-not='Function {'

; X86: X86_64_RELOC_SUBTRACTOR
; X86-NEXT: X86_64_RELOC_UNSIGNED
; ARM64: ARM64_RELOC_SUBTRACTOR
; ARM64-NEXT: ARM64_RELOC_UNSIGNED
; OBJ: Name: _unused
; BOTH: Function {
; BOTH: At: 0x[[#%X,ADDR:]]
; BOTH: Name: _main
; BOTH: Base Address: 0x[[#%X,ADDR]]
; BOTH: ID: 0
; BOTH: Size: 0x{{[1-9A-F][0-9A-F]*}}
; BOTH: Frequency:

define i32 @unused() {
  ret i32 7
}

define i32 @main() {
  ret i32 0
}
