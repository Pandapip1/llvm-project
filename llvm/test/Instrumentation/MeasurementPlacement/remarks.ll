; RUN: opt -passes='assign-guid,function(measurement-placement)' -pass-remarks-output=%t.yaml -disable-output %s
; RUN: FileCheck %s < %t.yaml

@acc = global i64 0, align 8

; CHECK:      --- !Passed
; CHECK-NEXT: Pass: measurement-placement
; CHECK-NEXT: Name: PlacedAdd
; CHECK-NEXT: DebugLoc: { File: work.rs, Line: 5, Column: 0 }
; CHECK-NEXT: Function: copy
; CHECK-NEXT: Args:
; CHECK-NEXT:   - GUID: {{'?}}{{[0-9]+}}{{'?$}}
; CHECK-NEXT:   - Accumulator: acc
; CHECK-NEXT:   - Kind: libc
; CHECK-NEXT:   - K: {{'?}}bytes*2{{'?$}}
; CHECK-NEXT:   - Origin: {{'?}}101/203/7:8{{'?$}}
; CHECK-NEXT: ...
define void @copy(ptr %d, ptr %s, i64 %n) !dbg !32 {
  call void @llvm.memcpy.p0.p0.i64(ptr %d, ptr %s, i64 %n, i1 false), !measurement.byte_cost !2, !llvm.measurement !23, !dbg !42
  ret void
}

; CHECK:      --- !Passed
; CHECK-NEXT: Pass: measurement-placement
; CHECK-NEXT: Name: PlacedAdd
; CHECK-NEXT: DebugLoc: { File: work.rs, Line: 2, Column: 0 }
; CHECK-NEXT: Function: two_regions
; CHECK-NEXT: Args:
; CHECK-NEXT:   - GUID: {{'?}}{{[0-9]+}}{{'?$}}
; CHECK-NEXT:   - Accumulator: acc
; CHECK-NEXT:   - Kind: block
; CHECK-NEXT:   - K: {{'?}}2{{'?$}}
; CHECK-NEXT:   - Origin: {{'?}}340282366920938463463374607431768211455/200/{{'?$}}
; CHECK-NEXT: ...
; CHECK-NEXT: --- !Passed
; CHECK-NEXT: Pass: measurement-placement
; CHECK-NEXT: Name: PlacedAdd
; CHECK-NEXT: DebugLoc: { File: work.rs, Line: 3, Column: 0 }
; CHECK-NEXT: Function: two_regions
; CHECK-NEXT: Args:
; CHECK-NEXT:   - GUID: {{'?}}{{[0-9]+}}{{'?$}}
; CHECK-NEXT:   - Accumulator: acc
; CHECK-NEXT:   - Kind: loop
; CHECK-NEXT:   - K: {{'?}}10*4{{'?$}}
; CHECK-NEXT:   - Origin: {{'?}}101/201/{{'?$}}
; CHECK-NEXT:   - Origin: {{'?}}101/202/7:8{{'?$}}
; CHECK-NEXT: ...
; CHECK-NOT:  PlacedAdd
define void @two_regions(ptr %p) !dbg !31 {
entry:
  store i32 1, ptr %p, align 4, !llvm.measurement !22, !dbg !40
  br label %loop, !measurement.block_cost !2, !dbg !41
loop:
  %i = phi i64 [ 0, %entry ], [ %i.next, %latch ]
  store i32 0, ptr %p, align 4, !llvm.measurement !20
  br label %latch, !measurement.block_cost !1
latch:
  %i.next = add nuw nsw i64 %i, 1, !llvm.measurement !21
  %done = icmp eq i64 %i.next, 10
  br i1 %done, label %exit, label %loop, !measurement.block_cost !3
exit:
  ret void
}

declare void @llvm.memcpy.p0.p0.i64(ptr, ptr, i64, i1)

!llvm.dbg.cu = !{!30}
!llvm.module.flags = !{!34}

!1 = !{ptr @acc, i64 1}
!2 = !{ptr @acc, i64 2}
!3 = !{ptr @acc, i64 3}

!20 = !{!50}
!21 = !{!51}
!22 = !{!52}
!23 = !{!53}
!50 = !{i128 101, i128 201, !60, !61}
!51 = !{i128 101, i128 202, !62, !61}
!52 = !{i128 -1, i128 200, !60, !61}
!53 = !{i128 101, i128 203, !62, !61}
!60 = !{}
!61 = !{!60}
!62 = !{!63}
!63 = !{i128 7, i128 8}

!30 = distinct !DICompileUnit(language: DW_LANG_C99, file: !33, emissionKind: FullDebug)
!31 = distinct !DISubprogram(name: "two_regions", scope: !33, file: !33, line: 1, type: !35, unit: !30, spFlags: DISPFlagDefinition)
!32 = distinct !DISubprogram(name: "copy", scope: !33, file: !33, line: 4, type: !35, unit: !30, spFlags: DISPFlagDefinition)
!33 = !DIFile(filename: "work.rs", directory: "/src")
!34 = !{i32 2, !"Debug Info Version", i32 3}
!35 = !DISubroutineType(types: !36)
!36 = !{}
!40 = !DILocation(line: 2, scope: !31)
!41 = !DILocation(line: 3, scope: !31)
!42 = !DILocation(line: 5, scope: !32)
