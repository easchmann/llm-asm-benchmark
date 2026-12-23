    .text
    .globl atax
    .type atax, @function
atax:
    # r11 = n rounded down to a multiple of four
    movq    %rsi, %r11
    andq    $-4, %r11

    # Clear y[0..n-1].
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %r10d, %r10d
.Lclear_vector:
    cmpq    %r11, %r10
    jge     .Lclear_scalar
    vmovupd %ymm0, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Lclear_vector

.Lclear_scalar:
    cmpq    %rsi, %r10
    jge     .Lrow_test
    vmovsd  %xmm0, (%r8,%r10,8)
    incq    %r10
    jmp     .Lclear_scalar

.Lrow_test:
    testq   %rdi, %rdi
    jle     .Ldone

    # Compute the dot product A[row,:] * x, with four vector accumulators.
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %r10d, %r10d
.Ldot_vector:
    cmpq    %r11, %r10
    jge     .Ldot_reduce
    vmovupd (%rdx,%r10,8), %ymm1
    vmulpd  (%rcx,%r10,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r10
    jmp     .Ldot_vector

.Ldot_reduce:
    # Add the high two lanes to the low two, then reduce the final pair.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ldot_scalar:
    cmpq    %rsi, %r10
    jge     .Ldot_done
    vmovsd  (%rdx,%r10,8), %xmm1
    vmulsd  (%rcx,%r10,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r10
    jmp     .Ldot_scalar

.Ldot_done:
    # tmp[i] = s, and broadcast s for the vector y update.
    vmovsd  %xmm0, (%r9)
    vbroadcastsd (%r9), %ymm2
    xorl    %r10d, %r10d

    # y[j] += A[row,j] * s.
.Ly_vector:
    cmpq    %r11, %r10
    jge     .Ly_scalar
    vmovupd (%rdx,%r10,8), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vmovupd (%r8,%r10,8), %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Ly_vector

.Ly_scalar:
    cmpq    %rsi, %r10
    jge     .Lrow_next
    vmovsd  (%rdx,%r10,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r8,%r10,8), %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%r10,8)
    incq    %r10
    jmp     .Ly_scalar

.Lrow_next:
    leaq    (%rdx,%rsi,8), %rdx
    addq    $8, %r9
    decq    %rdi
    jmp     .Lrow_test

.Ldone:
    vzeroupper
    ret
    .size atax, .-atax

    .section .note.GNU-stack,"",@progbits
