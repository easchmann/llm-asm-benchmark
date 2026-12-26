.globl gemver
.text

/*
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x,
 *             const double *y, const double *z)
 * System V AMD64 calling convention.
 * All floating-point comparisons use double precision.
 * AVX2 is used for vectorization (4 doubles per YMM register).
 */

gemver:
    /* Prologue: save callee-saved registers */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments that are passed in registers */
    movq    %rdi, %rbp          /* n */
    movq    %rdx, %rbx          /* A */
    movq    %rcx, %r12          /* u1 */
    movq    %r8,  %r13          /* v1 */
    movq    %r9,  %r14          /* u2 */

    /* Load stack arguments (after pushes, offsets are as follows) */
    movq    56(%rsp), %r15      /* v2 */
    movq    64(%rsp), %rsi      /* w */
    movq    72(%rsp), %rdi      /* x */
    movq    80(%rsp), %rcx      /* y */
    movq    88(%rsp), %r8       /* z */

    /* Save alpha and beta in non‑volatile XMM registers */
    vmovapd %xmm0, %xmm8        /* alpha */
    vmovapd %xmm1, %xmm9        /* beta */

    /* ------------------------------------------------------------ */
    /* Step 1: A = A + u1 * v1^T + u2 * v2^T                       */
    /* ------------------------------------------------------------ */
    xorl    %eax, %eax          /* i = 0 */
.L1_outer:
    cmpq    %rbp, %rax          /* i < n ? */
    jge     .L1_done

    /* compute A_row = A + i*n*8 */
    movq    %rax, %rdx
    imulq   %rbp, %rdx
    shlq    $3, %rdx
    leaq    (%rbx, %rdx), %r10  /* row pointer */

    /* broadcast u1[i] and u2[i] */
    vmovsd  (%r12,%rax,8), %xmm10   /* u1[i] */
    vmovsd  (%r14,%rax,8), %xmm11   /* u2[i] */
    vbroadcastsd %xmm10, %ymm10
    vbroadcastsd %xmm11, %ymm11

    /* inner loop over j */
    xorl    %edx, %edx          /* j = 0 */
.L1_inner:
    cmpq    %rbp, %rdx
    jge     .L1_next_i

    /* check if at least 4 elements remain */
    movq    %rbp, %rcx
    subq    %rdx, %rcx
    cmpq    $4, %rcx
    jl      .L1_scalar

    /* vectorised 4‑element update */
    vmovupd (%r13,%rdx,8), %ymm0   /* v1[j..j+3] */
    vmovupd (%r15,%rdx,8), %ymm1   /* v2[j..j+3] */
    vmulpd  %ymm10, %ymm0, %ymm0   /* u1[i]*v1[j..] */
    vmulpd  %ymm11, %ymm1, %ymm1   /* u2[i]*v2[j..] */
    vaddpd  %ymm1, %ymm0, %ymm0    /* sum */
    vmovupd (%r10,%rdx,8), %ymm2   /* A[i*n+j..] */
    vaddpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%r10,%rdx,8)

    addq    $4, %rdx
    jmp     .L1_inner

.L1_scalar:
    /* scalar tail */
    vmovsd  (%r13,%rdx,8), %xmm0   /* v1[j] */
    vmovsd  (%r15,%rdx,8), %xmm1   /* v2[j] */
    vmulsd  %xmm10, %xmm0, %xmm0   /* u1[i]*v1[j] */
    vmulsd  %xmm11, %xmm1, %xmm1   /* u2[i]*v2[j] */
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%r10,%rdx,8), %xmm2
    vaddsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r10,%rdx,8)

    incq    %rdx
    jmp     .L1_inner

.L1_next_i:
    incq    %rax
    jmp     .L1_outer
.L1_done:

    /* ------------------------------------------------------------ */
    /* Step 2: x = x + beta * A^T * y + z                           */
    /* ------------------------------------------------------------ */
    movq    %rcx, %r9           /* y pointer (saved in r9) */

    /* first compute x += beta * A^T * y */
    xorl    %eax, %eax          /* j = 0 (rows of A) */
.L2_outer:
    cmpq    %rbp, %rax
    jge     .L2_add_z

    /* A_row = A + j*n*8 */
    movq    %rax, %rdx
    imulq   %rbp, %rdx
    shlq    $3, %rdx
    leaq    (%rbx, %rdx), %r10

    /* factor = beta * y[j] */
    vmovsd  (%r9,%rax,8), %xmm0
    vmulsd  %xmm9, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* inner loop over i (columns of A) */
    xorl    %edx, %edx          /* i = 0 */
.L2_inner:
    cmpq    %rbp, %rdx
    jge     .L2_next_j

    movq    %rbp, %rcx
    subq    %rdx, %rcx
    cmpq    $4, %rcx
    jl      .L2_scalar

    /* vectorised update of x[i..i+3] */
    vmovupd (%r10,%rdx,8), %ymm1   /* A[j*n+i..] */
    vmulpd  %ymm0, %ymm1, %ymm1    /* beta*y[j] * A[...] */
    vmovupd (%rdi,%rdx,8), %ymm2   /* x[i..] */
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%rdx,8)

    addq    $4, %rdx
    jmp     .L2_inner

.L2_scalar:
    vmovsd  (%r10,%rdx,8), %xmm1   /* A[j*n+i] */
    vmulsd  %xmm0, %xmm1, %xmm1    /* beta*y[j] * A */
    vmovsd  (%rdi,%rdx,8), %xmm2   /* x[i] */
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi,%rdx,8)

    incq    %rdx
    jmp     .L2_inner

.L2_next_j:
    incq    %rax
    jmp     .L2_outer

.L2_add_z:
    /* now x += z */
    xorl    %eax, %eax
.L2_z_loop:
    cmpq    %rbp, %rax
    jge     .L2_done
    vmovsd  (%r8,%rax,8), %xmm0    /* z[i] */
    vmovsd  (%rdi,%rax,8), %xmm1   /* x[i] */
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi,%rax,8)
    incq    %rax
    jmp     .L2_z_loop
.L2_done:

    /* ------------------------------------------------------------ */
    /* Step 3: w = w + alpha * A * x                                */
    /* ------------------------------------------------------------ */
    xorl    %eax, %eax          /* i = 0 */
.L3_outer:
    cmpq    %rbp, %rax
    jge     .L3_done

    /* A_row = A + i*n*8 */
    movq    %rax, %rdx
    imulq   %rbp, %rdx
    shlq    $3, %rdx
    leaq    (%rbx, %rdx), %r10

    /* sum = 0.0 */
    vxorpd  %xmm0, %xmm0, %xmm0

    /* inner dot product over j */
    xorl    %edx, %edx          /* j = 0 */
.L3_inner:
    cmpq    %rbp, %rdx
    jge     .L3_row_done
    vmovsd  (%r10,%rdx,8), %xmm1   /* A[i*n+j] */
    vmovsd  (%rdi,%rdx,8), %xmm2   /* x[j] */
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0
    incq    %rdx
    jmp     .L3_inner

.L3_row_done:
    /* w[i] += alpha * sum */
    vmovsd  (%rsi,%rax,8), %xmm1   /* w[i] */
    vmulsd  %xmm8, %xmm0, %xmm0    /* alpha * sum */
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%rax,8)

    incq    %rax
    jmp     .L3_outer
.L3_done:

    /* ------------------------------------------------------------ */
    /* Epilogue                                                     */
    /* ------------------------------------------------------------ */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver
