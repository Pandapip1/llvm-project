set(LLVM_LINK_COMPONENTS
  BitReader
  Core
  Instrumentation
  Support
  )

add_llvm_tool(llvm-measurement-solve
  llvm-measurement-solve.cpp
  )
