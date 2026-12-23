set(LLVM_LINK_COMPONENTS
  Analysis
  AsmParser
  Core
  Instrumentation
  Passes
  ProfileData
  Support
  TargetParser
  TransformUtils
)

add_llvm_unittest(InstrumentationTests
  MeasurementByteLoopsTest.cpp
  MeasurementReachabilityTest.cpp
  MemProfUseTest.cpp
  PGOInstrumentationTest.cpp
  )

target_link_libraries(InstrumentationTests PRIVATE LLVMTestingSupport)
