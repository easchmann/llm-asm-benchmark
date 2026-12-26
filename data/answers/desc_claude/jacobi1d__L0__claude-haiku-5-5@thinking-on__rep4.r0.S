/*
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * Arguments (System V AMD64):
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Uses only caller-saved registers, so no prologue or epilogue saves are needed.
 * Each sweep processes two elements per iteration with SSE2 (movupd/addpd/divpd),
 * then handles a possible single leftover element with scalar code. Additions are
 * done in the same order as the C expression, and division is by 3.0 (not by a
 * reciprocal multiply), so the results match the reference bit for bit.
 */

    .text
    .globl jacobi1d
    .type  jacobi1d, @function

/*
 * SWEEP src, dst
 *   for (i = 1; i < n-1; i++)
 *       dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0;
 *
 * Register use: r8 = i, r9 = n-1 (exclusive bound), xmm3 = {3.0, 3.0},
 *               rax = scratch address. \@ makes each expansion's labels unique.
 */
    .macro SWEEP S, D
    movq    $1, %r8
.Lvec_\@:
    leaq    2(%r8), %rax            /* need i+2 <= n-1 to process pair (i, i+1) */
    cmpq    %r9, %rax
    jg      .Ltail_\@
    leaq    (\S,%r8,8), %rax        /* rax = &src[i] */
    movupd  -8(%rax), %xmm0         /* src[i-1], src[i]   */
    movupd  (%rax), %xmm1           /* src[i],   src[i+1] */
    movupd  8(%rax), %xmm2          /* src[i+1], src[i+2] */
    addpd   %xmm1, %xmm0            /* (src[i-1]+src[i]), (src[i]+src[i+1]) */
    addpd   %xmm2, %xmm0            /* ((src[i-1]+src[i])+src[i+1]), ... */
    divpd   %xmm3, %xmm0            /* divide by 3.0 */
    movupd  %xmm0, (\D,%r8,8)
    addq    $2, %r8
    jmp     .Lvec_\@
.Ltail_\@:
    cmpq    %r9, %r8
    jge     .Ldone_\@
    leaq    (\S,%r8,8), %rax
    movsd   -8(%rax), %xmm0
    addsd   (%rax), %xmm0
    addsd   8(%rax), %xmm0
    divsd   %xmm3, %xmm0
    movsd   %xmm0, (\D,%r8,8)
    incq    %r8
    jmp     .Ltail_\@
.Ldone_\@:
    .endm

jacobi1d:
    testq   %rdi, %rdi              /* tsteps <= 0: nothing to do */
    jle     .Lfinish

    leaq    -1(%rsi), %r9           /* r9 = n-1 */

    /* xmm3 = {3.0, 3.0}; 3.0 = 0x4008000000000000 */
    movabsq $0x4008000000000000, %rax
    movq    %rax, %xmm3
    unpcklpd %xmm3, %xmm3

.Louter:
    SWEEP   %rdx, %rcx              /* B[i] = f(A) */
    SWEEP   %rcx, %rdx              /* A[i] = f(B) */
    decq    %rdi
    jnz     .Louter

.Lfinish:
    ret

    .size jacobi1d, .-jacobi1d

    .section .note.GNU-stack,"",@progbits
