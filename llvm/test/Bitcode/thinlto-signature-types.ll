; RUN: opt -module-summary %s -o %t.bc
; RUN: llvm-dis %t.bc -o - | FileCheck %s
; RUN: llvm-bcanalyzer -dump %t.bc | FileCheck %s --check-prefix=BC
; RUN: llvm-dis %t.bc -o %t.ll
; RUN: llvm-as %t.ll -o - | llvm-dis -o - | FileCheck %s

%named = type { i64, i32 }

declare void @callee()

define void @dyn_call(ptr %f, ptr %self) {
  call void %f(ptr %self)
  call i32 %f(i32 1)
  call void @callee()
  call void asm sideeffect "", ""()
  ret void
}

define %named @named_return() {
  ret %named zeroinitializer
}

define { i64, i32 } @literal_return() {
  ret { i64, i32 } zeroinitializer
}

; CHECK-DAG: (name: "callee"
; CHECK-DAG: (name: "dyn_call", summaries: (function: ({{.*}}, signature: (function: [[VOID_PTR_PTR:[0-9]+]], indirectCalls: ([[VOID_PTR:[0-9]+]], [[I32_I32:[0-9]+]]))
; CHECK-DAG: (name: "named_return", summaries: (function: ({{.*}}, signature: (function: [[STRUCT:[0-9]+]])
; CHECK-DAG: (name: "literal_return", summaries: (function: ({{.*}}, signature: (function: [[STRUCT]])

; BC: <SIGNATURE_TYPES
