/* ==========================================================================
 *  void jacobi2d(long tsteps, long n, double *A, double *B);
 *
 *  x86-64 System V:  %rdi = tsteps   %rsi = n   %rdx = A   %rcx = B
 *
 *  A, B are n x n matrices stored row-major: element (i,j) = base[i*n + j].
 *  For every time step and every 1 <= i, j <= n-2
 *
 *      B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j]);
 *      A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j]);
 *
 *  Border elements are never written, so they keep their incoming values.
 *  A and B do not overlap, hence one sweep (dst = stencil(src)) reads an
 *  unmodified src and writes dst only: output elements are independent and
 *  may be produced in any order.
 *
 *  The per-element operation order is exactly the order of the C expression
 *  (centre, left, right, down, up, then * 0.2), so the results are
 *  bit-identical to a scalar implementation.
 *
 *  Inner loop: 4 columns per 256-bit AVX iteration, remaining columns one at
 *  a time with SSE2 double precision.  Only AVX/SSE2, no AVX-512, no calls.
 *
 *  All accesses stay inside the two arrays: columns j-1 .. j+4 are in
 *  [0, n-1] and rows i-1 .. i+1 are in [0, n-1] for every processed point.
 * ========================================================================== */

    .text

/* -------------------------------------------------------------------------
 *  PHASE src, dst :  dst[interior] = 0.2 * 5-point-stencil(src).
 *
 *  %rbx                    = 8*n (row stride)
 *  %r12 = src row i-1, col 1     %r13 = src row i,   col 1
 *  %r14 = src row i+1, col 1     %r15 = dst row i,   col 1
 *  %rbp = rows still to do       %r10 = scalar tail count
 *  %r11 = 4-column groups        %ymm2 / %xmm2 = 0.2
 *
 *  After finishing a row the pointers have advanced by 8*(n-2) bytes and
 *  need  stride - 8*(n-2) = 8*n - 8*n + 16 = 16  more bytes to reach the
 *  start of the next row.
 * ------------------------------------------------------------------------- */

    .macro  PHASE   src, dst

    leaq    8(\src), %r12             /* src row 0, col 1 (row i-1, i = 1)   */
    movq    %r12, %r13
    addq    %rbx, %r13                /* src row 1, col 1                    */
    movq    %r13, %r14
    addq    %rbx, %r14                /* src row 2, col 1                    */
    leaq    8(\dst), %r15
    addq    %rbx, %r15                /* dst row 1, col 1                    */

    movq    %rsi, %rbp                /* rows = n-2                          */
    subq    $2, %rbp

1:                                    /* -------------- one row ------------ */
    movq    %rsi, %r10                /* m = n-2 interior columns            */
    subq    $2, %r10
    movq    %r10, %r11
    andq    $3, %r10                  /* scalar tail columns                 */
    shrq    $2, %r11                  /* full 4-column groups                */

    testq   %r11, %r11
    je      3f
2:                                    /* ---- 4 columns per iteration ------ */
    vmovupd 0(%r13), %ymm0            /* A[i][j .. j+3]                      */
    vmovupd -8(%r13), %ymm1           /* A[i][j-1 .. j+2]                    */
    vaddpd  %ymm1, %ymm0, %ymm0       /* + A[i][j-1]                         */
    vmovupd 8(%r13), %ymm1            /* A[i][j+1 .. j+4]                    */
    vaddpd  %ymm1, %ymm0, %ymm0       /* + A[i][j+1]                         */
    vmovupd 0(%r14), %ymm1            /* A[i+1][j .. j+3]                    */
    vaddpd  %ymm1, %ymm0, %ymm0       /* + A[i+1][j]                         */
    vmovupd 0(%r12), %ymm1            /* A[i-1][j .. j+3]                    */
    vaddpd  %ymm1, %ymm0, %ymm0       /* + A[i-1][j]                         */
    vmulpd  %ymm2, %ymm0, %ymm0       /* * 0.2                               */
    vmovupd %ymm0, 0(%r15)            /* store                               */

    addq    $32, %r12
    addq    $32, %r13
    addq    $32, %r14
    addq    $32, %r15
    decq    %r11
    jne     2b

3:                                    /* ---- remaining single columns ----- */
    testq   %r10, %r10
    je      4f
5:
    vmovsd  0(%r13), %xmm0
    vaddsd  -8(%r13), %xmm0, %xmm0    /* + A[i][j-1]                         */
    vaddsd  8(%r13), %xmm0, %xmm0     /* + A[i][j+1]                         */
    vaddsd  0(%r14), %xmm0, %xmm0     /* + A[i+1][j]                         */
    vaddsd  0(%r12), %xmm0, %xmm0     /* + A[i-1][j]                         */
    vmulsd  %xmm2, %xmm0, %xmm0       /* * 0.2                               */
    vmovsd  %xmm0, 0(%r15)            /* store                               */

    addq    $8, %r12
    addq    $8, %r13
    addq    $8, %r14
    addq    $8, %r15
    decq    %r10
    jne     5b

4:                                    /* ---- step to the next row --------- */
    addq    $16, %r12                 /* stride - 8*(n-2) = 16               */
    addq    $16, %r13
    addq    $16, %r14
    addq    $16, %r15
    decq    %rbp
    jne     1b

    .endm

/* ========================================================================= */
    .p2align 4
    .globl  jacobi2d
    .type   jacobi2d, @function
jacobi2d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rdi, %rdi                /* tsteps <= 0 -> nothing to do        */
    jle     .Ldone
    cmpq    $3, %rsi                  /* n < 3      -> nothing to do         */
    jl      .Ldone

    movq    %rsi, %rbx
    shlq    $3, %rbx                  /* %rbx = 8*n = row stride             */
    vbroadcastsd .LC0(%rip), %ymm2    /* 0.2 in all four lanes               */

    .p2align 4
.Ltsteps:
    PHASE   %rdx, %rcx                /* B = stencil(A)                      */
    PHASE   %rcx, %rdx                /* A = stencil(B)                      */
    decq    %rdi
    jne     .Ltsteps

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   jacobi2d, .-jacobi2d

/* ------------------------------------------------------------------------- */
    .section .rodata,"a",@progbits
    .align  8
.LC0:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
