/*
 * jacobi1d.S - 1-D Jacobi stencil kernel (AVX, System V AMD64, GNU as).
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * Reference semantics:
 *   for (t = 0; t < tsteps; t++) {
 *       for (i = 1; i < n - 1; i++)
 *           B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *       for (i = 1; i < n - 1; i++)
 *           A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 *   }
 *
 * - Boundary elements A[0], A[n-1], B[0], B[n-1] are never written.
 * - Floating point ops are done in the same order/rounding as the
 *   scalar code: ((src[i-1] + src[i]) + src[i+1]) / 3.0, using a real
 *   division (not a multiply by the inexact reciprocal 1/3), so the
 *   vector result is bit-identical to the scalar reference.
 * - All memory accesses stay inside [base + 0, base + 8*n - 8]:
 *   the last vector touches source index 4*vcnt <= n-2 only, so it is
 *   safe for every runtime n >= 3.
 *
 * ABI: %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B.
 */

    .text
    .p2align 4
    .globl  jacobi1d
    .type   jacobi1d, @function

/*
 * HALFSTEP src, dst - one sweep of the 3-point stencil:
 *
 *     for i = 1 .. n-2:  dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
 *
 * Vector body computes 4 elements per iteration; a scalar tail of at
 * most 3 elements finishes the sweep.
 *
 * Requires: %rsi = n, %ymm5 = {3.0 x 4}.
 * Clobbers: %rax, %r8, %r9, %r10, %ymm0-%ymm2.
 * Preserves: the two pointer arguments, %rsi, %rdi, %ymm5.
 */
.macro  HALFSTEP src, dst
    movq    %rsi, %rax
    subq    $2, %rax            /* element count: n - 2 */
    jle     4f                  /* defensive; n >= 3 never taken */
    movq    %rax, %r10          /* saved for the scalar remainder */
    movq    \src, %r8           /* %r8 -> src[i-1]; first i is 1 */
    leaq    8(\dst), %r9        /* %r9 -> dst[i] */

    shrq    $2, %rax            /* vcnt = (n-2) / 4 full vectors */
    je      2f

    .p2align 4
1:
    vmovupd (%r8), %ymm0        /* src[i0-1 .. i0+2] */
    vmovupd 8(%r8), %ymm1       /* src[i0   .. i0+3] */
    vmovupd 16(%r8), %ymm2      /* src[i0+1 .. i0+4] */
    vaddpd  %ymm1, %ymm0, %ymm0 /* (src[i-1] + src[i]) */
    vaddpd  %ymm2, %ymm0, %ymm0 /*  + src[i+1] */
    vdivpd  %ymm5, %ymm0, %ymm0 /*  / 3.0 */
    vmovupd %ymm0, (%r9)        /* dst[i0 .. i0+3] */
    addq    $32, %r8
    addq    $32, %r9
    decq    %rax
    jne     1b

2:
    /* Scalar remainder: (n-2) & 3 elements.  After the vector loop
       %r8 already points at src[4*vcnt] (= src[i-1]) and %r9 at
       dst[4*vcnt+1] (= dst[i]); when vcnt == 0 they were set to
       src[0] and dst[1] above, which is exactly the same for i = 1. */
    andq    $3, %r10
    je      4f
3:
    vmovsd  (%r8), %xmm0            /* src[i-1] */
    vaddsd  8(%r8), %xmm0, %xmm0    /* + src[i] */
    vaddsd  16(%r8), %xmm0, %xmm0   /* + src[i+1] */
    vdivsd  %xmm5, %xmm0, %xmm0     /* / 3.0 */
    vmovsd  %xmm0, (%r9)            /* dst[i] */
    addq    $8, %r8
    addq    $8, %r9
    decq    %r10
    jne     3b
4:
.endm

jacobi1d:
    /* %ymm5 = {3.0, 3.0, 3.0, 3.0}; its low lane %xmm5 is used by vdivsd */
    vbroadcastsd .LC0(%rip), %ymm5

.Ltloop:
    testq   %rdi, %rdi          /* for (t = 0; t < tsteps; t++) */
    je      .Ldone
    HALFSTEP %rdx, %rcx         /* B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 */
    HALFSTEP %rcx, %rdx         /* A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 */
    decq    %rdi
    jmp     .Ltloop
.Ldone:
    vzeroupper
    ret

    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .p2align 5
.LC0:
    .double 3.0

    .section .note.GNU-stack, "", @progbits
