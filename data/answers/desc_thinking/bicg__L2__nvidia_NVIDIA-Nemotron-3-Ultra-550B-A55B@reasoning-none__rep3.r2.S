.section .text
.balign 16
.globl bicg
.type bicg, @function

/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 * Registers on entry (System V AMD64 ABI):
 *   RDI = m (columns)
 *   RSI = n (rows)
 *   RDX = A (n x m, row-major)
 *   RCX = s (output, size m)
 *   R8  = q (output, size n)
 *   R9  = p (input,  size m)
 *   [rsp+8] = r (input, size n)
 */
bicg:
    /* --- Prologue --- */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* --- Argument shuffle --- */
    movq    %rdi, %r12        /* r12 = m */
    movq    %rsi, %r13        /* r13 = n */
    movq    %rdx, %r14        /* r14 = A */
    movq    %rcx, %r15        /* r15 = s */
    movq    %r8,  %rbx        /* rbx = q */
    movq    %r9,  %r8         /* r8  = p */
    movq    16(%rbp), %r9     /* r9  = r */

    /* ================================================================
     * 1) q = A * p      (size n)
     *    for i = 0 .. n-1
     *        q[i] = sum_{j=0}^{m-1} A[i*m+j] * p[j]
     * ================================================================ */
    xorq    %rax, %rax                /* row index i = 0 */
.Lq_outer:
    cmpq    %r13, %rax
    jge     .Lq_outer_done

    /* Address of A[i * m] */
    imulq   %r12, %rax, %rdi          /* rdi = i * m */
    addq    %r14, %rdi                /* rdi = &A[i*m] */

    xorpd   %xmm0, %xmm0              /* accumulator = 0 */
    xorq    %rcx, %rcx                /* column index j = 0 */

    /* Process 4 doubles per iteration (AVX2, 256-bit = 4 x double) */
    movq    %r12, %rdx
    shrq    $2, %rdx                  /* rdx = m / 4 */
    testq   %rdx, %rdx
    jz      .Lq_scalar

.Lq_vec:
    vmovupd (%rdi,%rcx,8), %ymm1      /* load 4 A elements */
    vmovupd (%r8,%rcx,8), %ymm2       /* load 4 p elements */
    vmulpd  %ymm2, %ymm1, %ymm1       /* multiply */
    vhaddpd %ymm1, %ymm1, %ymm1       /* horizontal add pairs */
    vperm2f128 $0x1, %ymm1, %ymm1, %ymm3 /* swap 128-bit lanes */
    vaddpd  %ymm3, %ymm1, %ymm1       /* cross-lane add */
    vextractf128 $1, %ymm1, %xmm3     /* high 128 bits */
    vaddsd  %xmm3, %xmm1, %xmm1       /* add high to low */
    vaddsd  %xmm1, %xmm0, %xmm0       /* accumulate */

    addq    $4, %rcx
    decq    %rdx
    jnz     .Lq_vec

.Lq_scalar:
    /* Remainder loop (m % 4) */
    cmpq    %r12, %rcx
    jge     .Lq_store
.Lq_scalar_loop:
    vmovsd  (%rdi,%rcx,8), %xmm1
    vmulsd  (%r8,%rcx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    cmpq    %r12, %rcx
    jl      .Lq_scalar_loop

.Lq_store:
    vmovsd  %xmm0, (%rbx,%rax,8)      /* q[i] = accumulator */
    incq    %rax
    jmp     .Lq_outer

.Lq_outer_done:

    /* ================================================================
     * 2) s = A^T * r    (size m)
     *    for j = 0 .. m-1
     *        s[j] = sum_{i=0}^{n-1} A[i*m+j] * r[i]
     * ================================================================ */
    xorq    %rax, %rax                /* column index j = 0 */
.Ls_outer:
    cmpq    %r12, %rax
    jge     .Ls_outer_done

    xorpd   %xmm0, %xmm0              /* accumulator = 0 */
    xorq    %rcx, %rcx                /* row index i = 0 */

    /* Vector loop: process 4 rows at a time */
    movq    %r13, %rdx
    shrq    $2, %rdx                  /* rdx = n / 4 */
    testq   %rdx, %rdx
    jz      .Ls_scalar

.Ls_vec:
    /* Load 4 r values */
    vmovupd (%r9,%rcx,8), %ymm1       /* r[i..i+3] */

    /* Load A[i*m + j] for i..i+3 (strided by m) using scalar loads */
    imulq   %r12, %rcx, %rdi          /* rdi = i * m */
    addq    %rax, %rdi                /* rdi = i*m + j */
    vmovsd  (%r14,%rdi,8), %xmm2      /* A[i*m + j] */

    leaq    (%r12,%rcx,8), %rdi       /* rdi = (i+1)*m */
    addq    %rax, %rdi
    vmovsd  (%r14,%rdi,8), %xmm3      /* A[(i+1)*m + j] */

    leaq    (%r12,%rdi,8), %rdi       /* rdi = (i+2)*m */
    vmovsd  (%r14,%rdi,8), %xmm4      /* A[(i+2)*m + j] */

    leaq    (%r12,%rdi,8), %rdi       /* rdi = (i+3)*m */
    vmovsd  (%r14,%rdi,8), %xmm5      /* A[(i+3)*m + j] */

    /* Build ymm vector [A0, A1, A2, A3] from scalar loads */
    vinsertf128 $0, %xmm2, %ymm6, %ymm6   /* ymm6 = [A0, 0, 0, 0] */
    vinsertf128 $0, %xmm3, %ymm6, %ymm6   /* This doesn't work correctly. Use shuffle approach. */

    /* Correct shuffle approach to build YMM */
    vmovddup %xmm2, %xmm6             /* xmm6 = [A0, A0] */
    vmovddup %xmm3, %xmm7             /* xmm7 = [A1, A1] */
    vunpcklpd %xmm7, %xmm6, %xmm6     /* xmm6 = [A0, A1] */

    vmovddup %xmm4, %xmm7             /* xmm7 = [A2, A2] */
    vmovddup %xmm5, %xmm8             /* xmm8 = [A3, A3] */
    vunpcklpd %xmm8, %xmm7, %xmm7     /* xmm7 = [A2, A3] */

    vinsertf128 $1, %xmm7, %ymm6, %ymm2  /* ymm2 = [A0, A1, A2, A3] */

    vmulpd  %ymm1, %ymm2, %ymm1
    vhaddpd %ymm1, %ymm1, %ymm1
    vperm2f128 $0x1, %ymm1, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $4, %rcx
    decq    %rdx
    jnz     .Ls_vec

.Ls_scalar:
    cmpq    %r13, %rcx
    jge     .Ls_store
.Ls_scalar_loop:
    imulq   %r12, %rcx, %rdi          /* rdi = i * m */
    addq    %rax, %rdi                /* rdi = i*m + j */
    vmovsd  (%r14,%rdi,8), %xmm1
    vmulsd  (%r9,%rcx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    cmpq    %r13, %rcx
    jl      .Ls_scalar_loop

.Ls_store:
    vmovsd  %xmm0, (%r15,%rax,8)      /* s[j] = accumulator */
    incq    %rax
    jmp     .Ls_outer

.Ls_outer_done:

    /* --- Epilogue --- */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size bicg, .-bicg
