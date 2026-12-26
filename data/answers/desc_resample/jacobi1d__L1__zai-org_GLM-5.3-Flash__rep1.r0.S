/* jacobi1d - 1D Jacobi stencil, 5 points per grid line (actually 3-point), 2 sweeps per time step.
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64 ABI, GNU assembler, AT&T syntax.
 * Requires: SSE2, AVX (256-bit).  No AVX-512, no external calls.
 *
 * Per time step:
 *   B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for i = 1 .. n-2
 *   A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for i = 1 .. n-2
 * Elements 0 and n-1 are never written.
 *
 * Exactness: the arithmetic order ((A[i-1]+A[i])+A[i+1]) and a true division
 * by 3.0 are kept identical to the scalar C formulation.  Floating-point
 * addition is commutative bit-exactly, so the vectorized result is
 * bit-identical to the scalar reference.
 */

        .section .rodata.cst32, "a", @progbits
        .align 32
.LC3:   .double 3.0, 3.0, 3.0, 3.0     /* vector of 3.0 for division */

        .text

/* JACOBI_PASS SRC, DST
 * DST[i] = (SRC[i-1] + SRC[i] + SRC[i+1]) / 3  for i = 1 .. m   (m in %rsi)
 * Clobbers: %rax, %r8, %r9, %r10, %r11, %xmm0, %xmm1, %ymm0-3
 * %rsi (m) preserved.
 */
.macro JACOBI_PASS SRC, DST
        movq    %rsi, %rax
        shrq    $2, %rax                /* number of full 4-lane vectors */
        movq    %rax, %r9
        je      .Ltail\@                /* m < 4 -> all scalar */

        /* Vector loop: lane i0 = 4k+1 .. 4k+4.
         * %r10 -> SRC + 4k   (loads at +0/+8/+16 cover i0-1 .. i0+4;
         *                     reads stay within elements 0 .. n-1)
         * %r11 -> DST + (4k+1) (store covers exactly i0 .. i0+3)
         */
        movq    \SRC, %r10
        lea     8(\DST), %r11
.Lvec\@:
        vmovupd (%r10), %ymm0           /* SRC[i0-1 .. i0+2] */
        vmovupd 8(%r10), %ymm1          /* SRC[i0   .. i0+3] */
        vmovupd 16(%r10), %ymm2         /* SRC[i0+1 .. i0+4] */
        vaddpd  %ymm1, %ymm0, %ymm0     /* SRC[i-1] + SRC[i] */
        vaddpd  %ymm2, %ymm0, %ymm0     /* + SRC[i+1]          */
        vdivpd  .LC3(%rip), %ymm0, %ymm0
        vmovupd %ymm0, (%r11)
        addq    $32, %r10
        addq    $32, %r11
        decq    %r9
        jne     .Lvec\@

.Ltail\@:
        movq    %rsi, %rax
        andq    $3, %rax
        je      .Ldone\@                /* no remainder */

        /* Scalar tail: i = (m & ~3)+1 .. m
         * %r10 -> SRC + (m&~3)   (loads at +0/+8/+16 = i-1, i, i+1)
         * %r11 -> DST + i
         */
        movq    %rax, %r8
        movq    %rsi, %r10
        andq    $-4, %r10
        lea     (\SRC,%r10,8), %r10
        lea     (\DST,%r10,8), %r11
        addq    $8, %r11
.Lsc\@:
        vmovsd  (%r10), %xmm0
        vmovsd  8(%r10), %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0     /* SRC[i-1] + SRC[i] */
        vaddsd  16(%r10), %xmm0, %xmm0  /* + SRC[i+1]          */
        vdivsd  .LC3(%rip), %xmm0, %xmm0
        vmovsd  %xmm0, (%r11)
        addq    $8, %r10
        addq    $8, %r11
        decq    %r8
        jne     .Lsc\@
.Ldone\@:
.endm

        .p2align 4
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        /* %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B */
        subq    $2, %rsi                /* %rsi = m = n - 2 (interior count) */

.Ltime_step:
        JACOBI_PASS %rdx, %rcx          /* B[1..n-2] <- stencil of A */
        JACOBI_PASS %rcx, %rdx          /* A[1..n-2] <- stencil of B */
        decq    %rdi
        jne     .Ltime_step

        vzeroupper
        ret
        .size   jacobi1d, .-jacobi1d

        .section .note.GNU-stack, "", @progbits
