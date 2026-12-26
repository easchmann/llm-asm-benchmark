.text
.globl atax
.type atax, @function
atax:
    /* r11 = n rounded down to a multiple of four. */
    movq    %rsi, %r11
    andq    $-4, %r11

    /* Clear y[0..n-1]. */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %r10d, %r10d
    cmpq    %r11, %r10
    jge     .Lclear_scalar_test

.Lclear_vector_loop:
    vmovupd %ymm0, (%r8,%r10,8)
    addq    $4, %r10
    cmpq    %r11, %r10
    jl      .Lclear_vector_loop

.Lclear_scalar_test:
    cmpq    %rsi, %r10
    jge     .Lrow_loop

.Lclear_scalar_loop:
    vmovsd  %xmm0, (%r8,%r10,8)
    incq    %r10
    cmpq    %rsi, %r10
    jl      .Lclear_scalar_loop

    /* rdx points to the current row; r9 points to tmp[i]. */
.Lrow_loop:
    /* Compute tmp[i] = dot(A[i][0..n-1], x[0..n-1]). */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %r10d, %r10d
    cmpq    %r11, %r10
    jge     .Ldot_reduce

.Ldot_vector_loop:
    vmovupd (%rdx,%r10,8), %ymm1
    vmulpd  (%rcx,%r10,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r10
    cmpq    %r11, %r10
    jl      .Ldot_vector_loop

.Ldot_reduce:
    /* Add the four partial sums, leaving their total in xmm0[0]. */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    cmpq    %rsi, %r10
    jge     .Ldot_store

.Ldot_scalar_loop:
    vmovsd  (%rdx,%r10,8), %xmm1
    vmulsd  (%rcx,%r10,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r10
    cmpq    %rsi, %r10
    jl      .Ldot_scalar_loop

.Ldot_store:
    vmovsd  %xmm0, (%r9)

    /* Update y[j] += A[i][j] * tmp[i]. */
    vbroadcastsd (%r9), %ymm2
    xorl    %r10d, %r10d
    cmpq    %r11, %r10
    jge     .Lupdate_scalar_test

.Lupdate_vector_loop:
    vmovupd (%rdx,%r10,8), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  (%r8,%r10,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%r10,8)
    addq    $4, %r10
    cmpq    %r11, %r10
    jl      .Lupdate_vector_loop

.Lupdate_scalar_test:
    cmpq    %rsi, %r10
    jge     .Lrow_advance

.Lupdate_scalar_loop:
    vmovsd  (%rdx,%r10,8), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  (%r8,%r10,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%r10,8)
    incq    %r10
    cmpq    %rsi, %r10
    jl      .Lupdate_scalar_loop

.Lrow_advance:
    leaq    (%rdx,%rsi,8), %rdx
    addq    $8, %r9
    decq    %rdi
    jne     .Lrow_loop

    vzeroupper
    ret
.size atax, .-atax

.section .note.GNU-stack,"",@progbits
