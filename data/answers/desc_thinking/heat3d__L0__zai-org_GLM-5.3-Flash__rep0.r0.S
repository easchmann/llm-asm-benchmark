/*
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * 5-point/7-point 3D heat stencil, vectorized along k with AVX (4 doubles).
 *
 *  B(i,j,k) = 0.125*(A(i+1,j,k) - 2*A(i,j,k) + A(i-1,j,k))
 *           + 0.125*(A(i,j+1,k) - 2*A(i,j,k) + A(i,j-1,k))
 *           + 0.125*(A(i,j,k+1) - 2*A(i,j,k) + A(i,j,k-1))
 *           + A(i,j,k)
 *           = 0.125*(6 neighbours) + 0.25*A(i,j,k)
 *
 * All stencil rows are addressed relative to the pointer rbx that points to
 * A[i-1][j-1][k] (the lowest-addressed of the six neighbour rows), so every
 * displacement is a non-negative register offset:
 *      A[i-1][j][k]   = rbx + 8*n            (r8)
 *      A[i][j-1][k]   = rbx + 8*n*n          (r12)
 *      A[i][j][k]     = rbx + 8*(n*n+n)      (r13)  == rbp
 *      A[i][j+1][k]   = rbx + 8*(n*n+2*n)    (r14)
 *      A[i+1][j][k]   = rbx + 8*(2*n*n+n)    (r15)
 * k+1 / k-1 lanes use rbp +/- 8.
 */
    .text
    .globl  heat3d
    .type   heat3d, @function
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $40, %rsp

    /* save current source / destination bases (swapped every pass) */
    movq    %rdx, (%rsp)                /* src */
    movq    %rcx, 8(%rsp)               /* dst */

    /* cnt = n - 2 (interior extent per axis) */
    movq    %rsi, %rax
    subq    $2, %rax
    movq    %rax, 16(%rsp)
    /* F = cnt / 4  : number of full 4-wide k blocks */
    movq    %rax, %rdx
    shrq    $2, %rdx
    movq    %rdx, 24(%rsp)
    /* r = cnt % 4  : scalar remainder count */
    andq    $3, %rax
    movq    %rax, 32(%rsp)

    /* r8  = 8*n           row stride (also offset of A[i-1][j][k]) */
    movq    %rsi, %r8
    shlq    $3, %r8
    /* r12 = 8*n*n         plane stride (also offset of A[i][j-1][k]) */
    movq    %rsi, %r12
    imulq   %rsi, %r12
    shlq    $3, %r12
    /* r13 = 8*(n*n+n)     offset of center A[i][j][k] */
    leaq    (%r12,%r8), %r13
    /* r14 = 8*(n*n+2*n)   offset of A[i][j+1][k] */
    leaq    (%r13,%r8), %r14
    /* r15 = 8*(2*n*n+n)   offset of A[i+1][j][k] */
    leaq    (%r13,%r12), %r15

    vbroadcastsd const_eighth(%rip), %ymm10
    vbroadcastsd const_quarter(%rip), %ymm11

    addq    %rdi, %rdi                  /* 2*tsteps passes (A->B, B->A) */

.Lpass:
    movq    16(%rsp), %rsi              /* i countdown */
.Li:
    /* r10 = src + (i-1)*8*n*n   : start of row A[i-1][j-1][*] for j == 1 */
    movq    16(%rsp), %rdx
    subq    %rsi, %rdx                  /* i - 1 */
    imulq   %r12, %rdx
    addq    (%rsp), %rdx
    movq    %rdx, %r10
    /* r11 = dst + ((i*n*n) + n)*8 : start of row dst[i][1][*] for j == 1 */
    movq    16(%rsp), %rdx
    subq    %rsi, %rdx
    imulq   %r12, %rdx
    addq    8(%rsp), %rdx
    addq    %r12, %rdx
    addq    %r8, %rdx
    movq    %rdx, %r11
    movq    16(%rsp), %rax              /* j countdown */

.Lj:
    leaq    8(%r10), %rbx               /* k cursor: A[i-1][j-1][1] */
    leaq    8(%r10,%r13), %rbp          /* k cursor: A[i][j][1]     */
    leaq    8(%r11), %r9                /* k cursor: dst[i][j][1]   */
    movq    24(%rsp), %rcx              /* number of full 4-lane blocks */
    testq   %rcx, %rcx
    jz      .Ltail

.Lfv:
    vmovupd    8(%rbp), %ymm0           /* A[i][j][k+1] */
    vmovupd    -8(%rbp), %ymm1          /* A[i][j][k-1] */
    vaddpd     %ymm1, %ymm0, %ymm0
    vmovupd    (%rbx,%r12), %ymm1       /* A[i][j-1][k] */
    vaddpd     %ymm1, %ymm0, %ymm0
    vmovupd    (%rbx,%r14), %ymm1       /* A[i][j+1][k] */
    vaddpd     %ymm1, %ymm0, %ymm0
    vmovupd    (%rbx,%r15), %ymm1       /* A[i+1][j][k] */
    vaddpd     %ymm1, %ymm0, %ymm0
    vmovupd    (%rbx,%r8), %ymm1        /* A[i-1][j][k] */
    vaddpd     %ymm1, %ymm0, %ymm0
    vmulpd     %ymm10, %ymm0, %ymm0     /* * 0.125 */
    vmovupd    (%rbp), %ymm2            /* A[i][j][k] */
    vmulpd     %ymm11, %ymm2, %ymm2     /* * 0.25  */
    vaddpd     %ymm2, %ymm0, %ymm0
    vmovupd    %ymm0, (%r9)
    addq       $32, %rbx
    addq       $32, %rbp
    addq       $32, %r9
    decq       %rcx
    jnz        .Lfv

.Ltail:
    movq    32(%rsp), %rdx              /* remainder count (0..3) */
    testq   %rdx, %rdx
    jz      .Ljnext
.Ltv:
    movsd     8(%rbp), %xmm0            /* A[i][j][k+1] */
    movsd     -8(%rbp), %xmm1           /* A[i][j][k-1] */
    addsd     %xmm1, %xmm0
    movsd     (%rbx,%r12), %xmm1        /* A[i][j-1][k] */
    addsd     %xmm1, %xmm0
    movsd     (%rbx,%r14), %xmm1        /* A[i][j+1][k] */
    addsd     %xmm1, %xmm0
    movsd     (%rbx,%r15), %xmm1        /* A[i+1][j][k] */
    addsd     %xmm1, %xmm0
    movsd     (%rbx,%r8), %xmm1         /* A[i-1][j][k] */
    addsd     %xmm1, %xmm0
    mulsd     const_eighth_s(%rip), %xmm0
    movsd     (%rbp), %xmm1             /* A[i][j][k] */
    mulsd     const_quarter_s(%rip), %xmm1
    addsd     %xmm1, %xmm0
    movsd     %xmm0, (%r9)
    addq      $8, %rbx
    addq      $8, %rbp
    addq      $8, %r9
    decq      %rdx
    jnz       .Ltv

.Ljnext:
    addq    %r8, %r10                   /* next j: src row A[i-1][j][*] */
    addq    %r8, %r11                   /* next j: dst row */
    decq    %rax
    jnz     .Lj
    decq    %rsi
    jnz     .Li

    /* swap source and destination for the second stencil pass */
    movq    8(%rsp), %rax
    movq    (%rsp), %rdx
    movq    %rax, (%rsp)
    movq    %rdx, 8(%rsp)
    decq    %rdi
    jnz     .Lpass

    addq    $40, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .section .rodata
    .align 32
const_eighth:
    .double 0.125, 0.125, 0.125, 0.125
const_quarter:
    .double 0.25, 0.25, 0.25, 0.25
const_eighth_s:
    .double 0.125
const_quarter_s:
    .double 0.25

    .section .note.GNU-stack,"",@progbits
