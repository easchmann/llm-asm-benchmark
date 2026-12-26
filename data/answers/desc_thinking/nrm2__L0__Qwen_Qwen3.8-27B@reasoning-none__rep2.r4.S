    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    # Return in xmm0

    testq   %rdi, %rdi
    je      .Lzero

    # rdi = n, rsi = x
    # Use r12 as loop counter, r13 as pointer (callee-saved, must save/restore)
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = x pointer
    vxorps  %xmm0, %xmm0, %xmm0   # accumulator = 0.0

.Lscalar_loop:
    testq   %r12, %r12
    je      .Ldone
    vmovsd  (%r13), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0
    addq    $8, %r13
    decq    %r12
    jne     .Lscalar_loop

.Ldone:
    # sqrt
    vsqrtsd %xmm0, %xmm0, %xmm0

    popq    %r14
    popq    %r13
    popq    %r12
    ret

.Lzero:
    vxorps  %xmm0, %xmm0, %xmm0
    ret

    .size nrm2, .-nrm2
