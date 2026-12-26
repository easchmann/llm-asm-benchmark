/* jacobi1d: PolyBench-style 1-D Jacobi stencil
 *
 *   void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 *   for (t = 0; t < tsteps; t++) {
 *       for (i = 1; i < n-1; i++) B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *       for (i = 1; i < n-1; i++) A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 *   }
 *
 * System V AMD64:
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Uses AVX (no AVX-512).  No calls, no stack frame needed.
 */

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

/* ---------------------------------------------------------------
 * SWEEP src, dst
 *
 * Computes dst[i] = (src[i-1] + src[i] + src[i+1]) * (1/3)
 * for i = 1 .. n-2.
 *
 * Registers used/clobbered:
 *   r8  = loop counter i
 *   r9  = scratch
 *   ymm0..ymm3 scratch; ymm4 holds the 1/3 broadcast (preserved)
 *   xmm4 low lane holds 1/3 for scalar ops
 *
 * \src and \dst are 64-bit register names holding the base pointers.
 * r10 holds "count" = n-2 (number of interior elements), assumed > 0.
 * r11 holds count rounded down to a multiple of 4.
 * ---------------------------------------------------------------
 */
    .macro  SWEEP src, dst
    xorl    %r8d, %r8d                  /* j = 0 ; i = j + 1       */
    testq   %r11, %r11
    jz      .Ltail\@

.Lvec\@:
    /* vector block: 4 outputs, indices i = j+1 .. j+4            */
    vmovupd (\src,%r8,8), %ymm0         /* src[j+0 .. j+3]  == i-1 */
    vmovupd 8(\src,%r8,8), %ymm1        /* src[j+1 .. j+4]  == i   */
    vmovupd 16(\src,%r8,8), %ymm2       /* src[j+2 .. j+5]  == i+1 */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, 8(\dst,%r8,8)        /* dst[j+1 .. j+4]         */
    addq    $4, %r8
    cmpq    %r11, %r8
    jb      .Lvec\@

.Ltail\@:
    cmpq    %r10, %r8
    jae     .Ldone\@
.Ltloop\@:
    vmovsd  (\src,%r8,8), %xmm0         /* src[i-1] */
    vaddsd  8(\src,%r8,8), %xmm0, %xmm0 /* src[i]   */
    vaddsd  16(\src,%r8,8), %xmm0, %xmm0/* src[i+1] */
    vmulsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, 8(\dst,%r8,8)
    addq    $1, %r8
    cmpq    %r10, %r8
    jb      .Ltloop\@

.Ldone\@:
    .endm


jacobi1d:
    .cfi_startproc

    /* nothing to do if tsteps <= 0 (contract says >= 1, be safe) */
    testq   %rdi, %rdi
    jle     .Lret

    /* count = n - 2 interior elements; n >= 3 so count >= 1 */
    leaq    -2(%rsi), %r10
    testq   %r10, %r10
    jle     .Lret

    /* r11 = count & ~3  -> number of elements done by the AVX loop */
    movq    %r10, %r11
    andq    $-4, %r11

    /* ymm4 = { 1/3, 1/3, 1/3, 1/3 } */
    vbroadcastsd .LC_third(%rip), %ymm4

    /* rdx = A, rcx = B, rdi = tsteps */
.Ltime:
    SWEEP   %rdx, %rcx                  /* B[i] <- avg of A       */
    SWEEP   %rcx, %rdx                  /* A[i] <- avg of B       */
    decq    %rdi
    jnz     .Ltime

    vzeroupper
.Lret:
    ret
    .cfi_endproc
    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align  8
.LC_third:
    .double 0.33333333333333333333333333333333
    .section .note.GNU-stack,"",@progbits
