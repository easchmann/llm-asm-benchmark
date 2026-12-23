    .text
    .globl atax
    .type atax, @function
atax:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments in callee-saved registers */
    movq    %rdi, %r12          /* m */
    movq    %rsi, %r13          /* n */
    movq    %rdx, %r14          /* A */
    movq    %rcx, %r15          /* x */
    movq    %r8,  %rbx          /* y */
    movq    %r9,  %rbp          /* tmp */

    /* Zero y[0..n-1] */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rbx, %rdi          /* rdi = &y[0] */
    movq    %r13, %rax
    shrq    $2, %rax
    je      .Lzero_y_rem
.Lzero_y_vec:
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %rax
    jnz     .Lzero_y_vec
.Lzero_y_rem:
    movq    %r13, %rax
    andq    $3, %rax
    je      .Lzero_y_done
.Lzero_y_scalar:
    movq    $0, (%rdi)
    addq    $8, %rdi
    decq    %rax
    jnz     .Lzero_y_scalar
.Lzero_y_done:

    /* Outer loop: for (i = 0; i < m; i++) */
    xorq    %r8, %r8            /* i = 0 */
.Louter:
    cmpq    %r12, %r8
    jge     .Lend_outer

    /* row = A + i * n */
    movq    %r8, %rax
    imulq   %r13, %rax
    leaq    (%r14,%rax,8), %r10 /* r10 = &A[i*n] */

    /* ---- tmp[i] = dot(A[i,:], x) ---- */
    vxorpd  %ymm0, %ymm0, %ymm0   /* vector accumulator */
    vxorpd  %xmm3, %xmm3, %xmm3   /* scalar accumulator for remainder */
    xorq    %r11, %r11            /* j = 0 */
    movq    %r13, %rax
    shrq    $2, %rax
    je      .Ldot_rem_start
.Ldot_vec:
    vmovupd (%r10,%r11,8), %ymm1  /* A[i*n+j] */
    vmovupd (%r15,%r11,8), %ymm2  /* x[j] */
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $4, %r11
    decq    %rax
    jnz     .Ldot_vec
.Ldot_rem_start:
    movq    %r13, %rax
    andq    $3, %rax
    je      .Ldot_combine
.Ldot_rem:
    vmovsd  (%r10,%r11,8), %xmm1
    vmulsd  (%r15,%r11,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    incq    %r11
    decq    %rax
    jnz     .Ldot_rem
.Ldot_combine:
    /* horizontal add vector accumulator */
    vperm2f128 $1, %ymm0, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm1
    vaddsd  %xmm3, %xmm1, %xmm1   /* xmm1 = tmp[i] */
    vmovsd  %xmm1, (%rbp,%r8,8)

    /* ---- y[j] += A[i*n+j] * tmp[i] ---- */
    vbroadcastsd %xmm1, %ymm4     /* broadcast tmp[i] */
    xorq    %r11, %r11            /* j = 0 */
    movq    %r13, %rax
    shrq    $2, %rax
    je      .Ly_rem_start
.Ly_vec:
    vmovupd (%r10,%r11,8), %ymm2  /* A[i*n+j] */
    vmovupd (%rbx,%r11,8), %ymm3  /* y[j] */
    vmulpd  %ymm2, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rbx,%r11,8)
    addq    $4, %r11
    decq    %rax
    jnz     .Ly_vec
.Ly_rem_start:
    movq    %r13, %rax
    andq    $3, %rax
    je      .Ly_done
.Ly_rem:
    vmovsd  (%r10,%r11,8), %xmm2
    vmulsd  %xmm4, %xmm2, %xmm2
    vmovsd  (%rbx,%r11,8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rbx,%r11,8)
    incq    %r11
    decq    %rax
    jnz     .Ly_rem
.Ly_done:

    incq    %r8
    jmp     .Louter
.Lend_outer:

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size atax, .-atax
