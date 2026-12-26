/* syrk: C = alpha * A * A^T + beta * C, lower triangle only
 *
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 *
 * Args (SysV AMD64):
 *   rdi = n
 *   rsi = m
 *   xmm0 = alpha
 *   xmm1 = beta
 *   rdx = C
 *   rcx = A
 */

    .globl syrk
    .text
    .p2align 4
syrk:
    /* Save callee-owned data we need */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rdi, %rdi
    jle     .Ldone
    testq   %rsi, %rsi
    jle     .Ldone

    movq    %rdi, %r8          /* n */
    movq    %rsi, %r9          /* m */
    movq    %rdx, %r10         /* C */
    movq    %rcx, %r11         /* A */

    /* broadcast alpha, beta into ymm regs */
    vmovddup %xmm0, %xmm2
    vinsertf128 $1, %xmm2, %ymm2, %ymm2   /* ymm2 = alpha x4 */
    vmovddup %xmm1, %xmm3
    vinsertf128 $1, %xmm3, %ymm3, %ymm3   /* ymm3 = beta x4 */
    vmovsd  %xmm0, %xmm0, %xmm8   /* scalar alpha */
    vmovsd  %xmm1, %xmm1, %xmm9   /* scalar beta */

    /* r8 = n, r9 = m, r10 = C, r11 = A */
    xorq    %r12, %r12         /* i = 0 */

.Lrow_loop:
    cmpq    %r8, %r12
    jge     .Ldone

    /* row pointer for A[i], size m doubles */
    movq    %r12, %rax
    imulq   %r9, %rax          /* i*m */
    leaq    (%r11,%rax,8), %r13  /* A_i = A + i*m */

    /* C row pointer: C + i*n */
    movq    %r12, %rax
    imulq   %r8, %rax          /* i*n */
    leaq    (%r10,%rax,8), %r14  /* Crow = C + i*n */

    xorq    %r15, %r15         /* j = 0 */

.Lcol_loop:
    cmpq    %r12, %r15
    jg      .Lrow_next         /* j > i -> done with this row */

    /* A row j pointer */
    movq    %r15, %rax
    imulq   %r9, %rax
    leaq    (%r11,%rax,8), %rbx   /* A_j = A + j*m */

    /* compute dot product of A_i and A_j over m elements, using AVX */
    xorq    %rcx, %rcx          /* k = 0 */
    vxorpd  %ymm4, %ymm4, %ymm4 /* accumulator vector */
    vxorpd  %xmm5, %xmm5, %xmm5 /* scalar accumulator */

    movq    %r9, %rbp
    cmpq    $4, %rbp
    jl      .Lscalar_tail_setup

    /* process 4 at a time */
.Lvec_loop:
    movq    %r9, %rax
    subq    %rcx, %rax
    cmpq    $4, %rax
    jl      .Lscalar_tail_setup

    vmovupd (%r13,%rcx,8), %ymm6
    vmovupd (%rbx,%rcx,8), %ymm7
    vmulpd  %ymm6, %ymm7, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4
    addq    $4, %rcx
    jmp     .Lvec_loop

.Lscalar_tail_setup:
    /* horizontal sum of ymm4 into xmm5 */
    vextractf128 $1, %ymm4, %xmm6
    vaddpd  %xmm6, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vmovsd  %xmm4, %xmm5, %xmm5   /* xmm5 = partial sum (low) */

.Lscalar_loop:
    cmpq    %r9, %rcx
    jge     .Ldot_done
    vmovsd  (%r13,%rcx,8), %xmm6
    vmovsd  (%rbx,%rcx,8), %xmm7
    vmulsd  %xmm7, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    incq    %rcx
    jmp     .Lscalar_loop

.Ldot_done:
    /* result dot product in xmm5 (low double) */
    /* C[i*n+j] = alpha*dot + beta*C[i*n+j] */
    vmulsd  %xmm8, %xmm5, %xmm5       /* alpha * dot */
    vmovsd  (%r14,%r15,8), %xmm6      /* load C element */
    vmulsd  %xmm9, %xmm6, %xmm6       /* beta * C */
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, (%r14,%r15,8)

    incq    %r15
    jmp     .Lcol_loop

.Lrow_next:
    incq    %r12
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
