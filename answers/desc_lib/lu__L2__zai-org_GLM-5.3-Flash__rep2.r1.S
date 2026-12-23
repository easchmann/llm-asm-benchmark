/*
 * long lu(long n, double *A, long *ipiv)
 *
 * LU factorization with partial (row) pivoting: P A = L U.
 *   A[i*n+j] = L[i][j] for i > j, A[i*n+j] = U[i][j] for i <= j.
 *   ipiv[k] = pivot row index for step k (0-based).
 * Returns k+1 for the first zero-pivot step k, or 0 if none.
 *
 * GNU assembler, AT&T syntax, x86-64 System V. SSE2/AVX/AVX2 only.
 */

    .text
    .p2align 4
    .globl  lu
    .type   lu, @function

/* Register usage:
 *   rdi = n (constant), rsi = A (constant), rdx = &ipiv[k] (advances)
 *   r11 = 8*n  (row stride in bytes)
 *   r8  = k (current step), r9 = pivot row p
 *   r13 = &A[k*n] (row k base), rbx = first zero-pivot k, or -1
 *   r10/r12/r14/r15/rcx/rax = scratch
 *   xmm14 = |0x7fff...| mask, xmm15 = 0.0
 */
lu:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r11
    shlq    $3, %r11                /* r11 = 8*n */
    movq    %rsi, %r13              /* r13 = &A[k*n], k = 0 */
    xorl    %r8d, %r8d              /* k = 0 */
    movq    $-1, %rbx               /* no zero pivot seen yet */
    xorps   %xmm15, %xmm15          /* 0.0 */
    movabsq $0x7fffffffffffffff, %rax
    movq    %rax, %xmm14
    unpcklpd %xmm14, %xmm14         /* abs mask in both lanes */

.Lkloop:
    /* ---- pivot search down column k: smallest i >= k with |A[i][k]| max */
    leaq    (%r13,%r8,8), %r10      /* &A[k][k] */
    movsd   (%r10), %xmm0
    andpd   %xmm14, %xmm0
    movq    %r8, %r9                /* best = k */
    movq    %rdi, %rcx
    subq    %r8, %rcx
    decq    %rcx                    /* count = n - k - 1 */
    jle     .Lsearch_done
    leaq    1(%r8), %rax            /* i = k + 1 */
.Lsearch:
    addq    %r11, %r10              /* next row, same column k */
    movsd   (%r10), %xmm1
    andpd   %xmm14, %xmm1
    comisd  %xmm0, %xmm1
    jbe     1f                      /* "<=" keeps the smaller index */
    movapd  %xmm1, %xmm0
    movq    %rax, %r9
1:
    incq    %rax
    decq    %rcx
    jnz     .Lsearch
.Lsearch_done:
    /* ---- zero pivot: no interchange, no division this step ---- */
    comisd  %xmm15, %xmm0
    jne     .Lnonzero
    movq    %r8, (%rdx)             /* ipiv[k] = k (all candidates zero) */
    testq   %rbx, %rbx
    jns     2f                      /* first failure already recorded */
    movq    %r8, %rbx
2:
    jmp     .Lnext

.Lnonzero:
    movq    %r9, (%rdx)             /* ipiv[k] = p */

    /* ---- swap entire rows k and p ---- */
    cmpq    %r8, %r9
    je      .Lnoswap
    movq    %r9, %rax
    imulq   %r11, %rax              /* p * 8*n bytes */
    leaq    (%rsi,%rax), %r14       /* row p base */
    movq    %r13, %rcx              /* row k base */
    movq    %r14, %r10
    movq    %rdi, %rax              /* n doubles */
.Lswap4:
    cmpq    $4, %rax
    jb      .Lswapt
    movupd  (%rcx), %xmm0
    movupd  16(%rcx), %xmm1
    movupd  (%r10), %xmm2
    movupd  16(%r10), %xmm3
    movupd  %xmm2, (%rcx)
    movupd  %xmm3, 16(%rcx)
    movupd  %xmm0, (%r10)
    movupd  %xmm1, 16(%r10)
    addq    $32, %rcx
    addq    $32, %r10
    subq    $4, %rax
    jmp     .Lswap4
.Lswapt:
    testq   %rax, %rax
    jz      .Lnoswap
.Lswap1:
    movsd   (%rcx), %xmm0
    movsd   (%r10), %xmm1
    movsd   %xmm1, (%rcx)
    movsd   %xmm0, (%r10)
    addq    $8, %rcx
    addq    $8, %r10
    decq    %rax
    jnz     .Lswap1
.Lnoswap:
    /* ---- divide column k below pivot by the pivot ---- */
    movsd   (%r13,%r8,8), %xmm1     /* pivot U[k][k] */
    movq    %rdi, %rax
    subq    %r8, %rax
    decq    %rax
    jle     .Lnext                  /* no rows below */
    leaq    (%r13,%r8,8), %r10      /* &A[k][k] */
    addq    %r11, %r10              /* &A[(k+1)*n + k] */
.Lscale:
    movsd   (%r10), %xmm0
    divsd   %xmm1, %xmm0
    movsd   %xmm0, (%r10)
    addq    %r11, %r10
    decq    %rax
    jnz     .Lscale

    /* ---- rank-1 update of the trailing submatrix ---- */
    movq    %rdi, %rax
    subq    %r8, %rax
    decq    %rax                    /* rows = cols = n - k - 1 */
    jle     .Lnext
    movq    %r13, %r12
    addq    %r11, %r12              /* &A[(k+1)*n] */
    movq    %r12, %r15
    movq    %rax, %rcx
    imulq   %r11, %rcx              /* C * 8*n */
    addq    %rcx, %r15              /* sentinel = &A[n*n] */
.Lrow:
    vbroadcastsd (%r12,%r8,8), %ymm3    /* f = L[i][k] */
    leaq    8(%r13,%r8,8), %rcx         /* &A[k][k+1] (source row) */
    leaq    8(%r12,%r8,8), %r14         /* &A[i][k+1] (target row) */
    movq    %rdi, %rax
    subq    %r8, %rax
    decq    %rax                        /* columns = n - k - 1 */
.Lcol:
    cmpq    $4, %rax
    jb      .Lcolt
    vmovupd (%rcx), %ymm0
    vmovupd (%r14), %ymm1
    vmulpd  %ymm3, %ymm0, %ymm0
    vsubpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r14)
    addq    $32, %rcx
    addq    $32, %r14
    subq    $4, %rax
    jmp     .Lcol
.Lcolt:
    testq   %rax, %rax
    jz      .Lcoldone
.Lcol1:
    movsd   (%rcx), %xmm0
    mulsd   %xmm3, %xmm0
    movsd   (%r14), %xmm1
    subsd   %xmm0, %xmm1
    movsd   %xmm1, (%r14)
    addq    $8, %rcx
    addq    $8, %r14
    decq    %rax
    jnz     .Lcol1
.Lcoldone:
    addq    %r11, %r12              /* next row */
    cmpq    %r15, %r12
    jb      .Lrow

.Lnext:
    addq    %r11, %r13              /* advance row k base */
    addq    $8, %rdx                /* advance ipiv */
    incq    %r8                     /* k++ */
    cmpq    %rdi, %r8
    jb      .Lkloop

    /* ---- return first zero-pivot index + 1, or 0 ---- */
    testq   %rbx, %rbx
    js      .Lok
    leaq    1(%rbx), %rax
    jmp     .Lret
.Lok:
    xorl    %eax, %eax
.Lret:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   lu, .-lu
