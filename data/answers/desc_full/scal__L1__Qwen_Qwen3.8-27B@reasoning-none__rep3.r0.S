    .file   "scal.s"
    .globl  scal
    .type   scal, @function
scal:
    .cfi_startproc
    # System V x86-64 calling convention:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (double *)
    
    testq   %rdi, %rdi
    je      .Ldone
    
    # Simple scalar loop using SSE2
    # Each iteration: multiply x[0] by a, advance pointer, decrement counter
    .Lloop:
    vmulsd  (%rsi), %xmm0, %xmm1
    vmovsd  %xmm1, (%rsi)
    addq    $8, %rsi
    decq    %rdi
    jne     .Lloop
    
    .Ldone:
    ret
    
    .cfi_endproc
    .size   scal, .-scal
