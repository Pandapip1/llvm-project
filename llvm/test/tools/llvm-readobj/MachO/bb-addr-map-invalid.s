# REQUIRES: x86
# RUN: llvm-mc -triple=x86_64-apple-macos -filetype=obj %s -o %t.o
# RUN: llvm-readobj --bb-addr-map %t.o 2>&1 | FileCheck %s --check-prefix=MISSING
# RUN: llvm-mc -triple=x86_64-apple-macos -filetype=obj -defsym WRONG_WIDTH=1 %s -o %t.wrong.o
# RUN: llvm-readobj --bb-addr-map %t.wrong.o 2>&1 | FileCheck %s --check-prefix=WIDTH

# MISSING: warning: {{.*}}missing BB address map relocation at offset 3
# WIDTH: warning: {{.*}}invalid BB address map difference relocation

.text
_main:
  ret
.section __LLVM_BB_MAP,__llvm_bb_addr,regular,live_support
_record:
.byte 5
.short 0
Lfield:
.ifdef WRONG_WIDTH
.long _main-Lfield
.long 0
.else
.quad 0
.endif
.byte 0
