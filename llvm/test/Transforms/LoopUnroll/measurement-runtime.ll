; RUN: opt -passes=loop-unroll -unroll-runtime -unroll-count=4 -unroll-runtime-epilog=true -S %s | FileCheck %s --check-prefix=EPILOG
; RUN: opt -passes=loop-unroll -unroll-runtime -unroll-count=4 -unroll-runtime-epilog=false -S %s | FileCheck %s --check-prefix=PROLOG

define void @runtime(ptr %p, i64 %n) {
entry:
  br label %body

body:
  %iv = phi i64 [ 0, %entry ], [ %next, %body ]
  %addr = getelementptr inbounds i64, ptr %p, i64 %iv
  store i64 %iv, ptr %addr, align 8, !llvm.measurement !0
  %next = add nuw i64 %iv, 1
  %more = icmp ult i64 %next, %n
  br i1 %more, label %body, label %exit, !llvm.loop !7

exit:
  ret void
}

; EPILOG-LABEL: define void @runtime(
; EPILOG: body.epil:
; EPILOG: store i64 {{.*}}, !llvm.measurement ![[RE:[0-9]+]]
; EPILOG: br i1 {{.*}}, !llvm.loop ![[LE:[0-9]+]]

; PROLOG-LABEL: define void @runtime(
; PROLOG: body.prol:
; PROLOG: store i64 {{.*}}, !llvm.measurement ![[RP:[0-9]+]]
; PROLOG: br i1 {{.*}}, !llvm.loop ![[LP:[0-9]+]]
; PROLOG: {{^}}body:
; PROLOG: store i64 {{.*}}, !llvm.measurement ![[RM:[0-9]+]]

!0 = !{!1}
!1 = !{i128 1, i128 2, !2, !3}
!2 = !{}
!3 = !{!4}
!4 = !{!5}
!5 = !{i128 12, !6}
!6 = distinct !{i8 0}
!7 = distinct !{!7, !8}
!8 = !{!"llvm.loop.measurement", i128 12, !6}

; EPILOG-DAG: ![[RE]] = !{![[RECE:[0-9]+]]}
; EPILOG-DAG: ![[RECE]] = !{i128 1, i128 2, !{{[0-9]+}}, ![[SETE:[0-9]+]]}
; EPILOG-DAG: ![[SETE]] = !{![[PTE:[0-9]+]]}
; EPILOG-DAG: ![[PTE]] = !{![[AXE:[0-9]+]]}
; EPILOG-DAG: ![[AXE]] = !{i128 12, ![[IDXE:[0-9]+]]}
; EPILOG-DAG: ![[IDXE]] = !{i8 2, ![[OFFE:[0-9]+]], ![[ORDE:[0-9]+]]}
; EPILOG-DAG: ![[OFFE]] = distinct !{i8 4}
; EPILOG-DAG: ![[ORDE]] = distinct !{i8 0}
; EPILOG-DAG: ![[OPTE:[0-9]+]] = !{!"llvm.loop.measurement", i128 12, ![[ORDE]]}
; EPILOG-DAG: ![[LE]] = distinct !{![[LE]],{{.*}} ![[OPTE]]{{[,}]}}
; PROLOG-DAG: ![[RP]] = !{![[RECP:[0-9]+]]}
; PROLOG-DAG: ![[RECP]] = !{i128 1, i128 2, !{{[0-9]+}}, ![[SETP:[0-9]+]]}
; PROLOG-DAG: ![[SETP]] = !{![[PTP:[0-9]+]]}
; PROLOG-DAG: ![[PTP]] = !{![[AXP:[0-9]+]]}
; PROLOG-DAG: ![[AXP]] = !{i128 12, ![[ORDP:[0-9]+]]}
; PROLOG-DAG: ![[ORDP]] = distinct !{i8 0}
; PROLOG-DAG: ![[OPTP:[0-9]+]] = !{!"llvm.loop.measurement", i128 12, ![[ORDP]]}
; PROLOG-DAG: ![[LP]] = distinct !{![[LP]],{{.*}} ![[OPTP]]{{[,}]}}
; PROLOG-DAG: ![[RM]] = !{![[RECM:[0-9]+]]}
; PROLOG-DAG: ![[RECM]] = !{i128 1, i128 2, !{{[0-9]+}}, ![[SETM:[0-9]+]]}
; PROLOG-DAG: ![[SETM]] = !{![[PTM:[0-9]+]]}
; PROLOG-DAG: ![[PTM]] = !{![[AXM:[0-9]+]]}
; PROLOG-DAG: ![[AXM]] = !{i128 12, ![[IDXM:[0-9]+]]}
; PROLOG-DAG: ![[IDXM]] = !{i8 2, ![[OFFM:[0-9]+]], ![[UNRM:[0-9]+]]}
; PROLOG-DAG: ![[OFFM]] = distinct !{i8 4}
; PROLOG-DAG: ![[UNRM]] = !{i8 2, ![[MULM:[0-9]+]], ![[ZEROM:[0-9]+]]}
; PROLOG-DAG: ![[MULM]] = !{i8 3, ![[ORDM:[0-9]+]], ![[FOURM:[0-9]+]]}
; PROLOG-DAG: ![[ORDM]] = distinct !{i8 0}
; PROLOG-DAG: ![[FOURM]] = !{i8 1, i32 4}
; PROLOG-DAG: ![[ZEROM]] = !{i8 1, i32 0}
