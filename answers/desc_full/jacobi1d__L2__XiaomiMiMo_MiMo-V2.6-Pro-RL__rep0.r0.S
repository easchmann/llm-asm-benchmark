/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 *   for (t = 0; t < tsteps; t++) {
 *       for (i = 1; i <= n-2; i++) B[i] = (A[i-1] + A[i] + A[i+1]) / 3;
 *       for (i = 1; i <= n-2; i++) A[i] = (B[i-1] + B[i] + B[i+1]) / 3;
 *   }
 *
 * System V AMD64:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * The two half-steps are completely independent element-wise computations
 * on disjoint arrays (A read / B written, then B read / A written), so the
 * interior points can be evaluated freely in any order and fully vectorised.
 * 4 doubles are processed per AVX iteration with three unaligned 4-element
 * loads (overlapping by one element), one division by 3.0 and one store.
 *
 * Registers kept live across the whole call and never clobbered:
 *   rdi = remaining time steps, rsi = n, rdx = A base, rcx = B base
 * Scratch: rax, r8, r9, r10, ymm0..ymm3 / xmm0.
 */

    .text

/* ------------------------------------------------------------------
 * STENCIL  src, dst
 *   dst[i] = (src[i-1] + src[i] + src[i+1]) / 3      for i = 1 .. n-2
 *
 * \src / \dst are register names holding the array base pointers.
 * ------------------------------------------------------------------ */
.macro STENCIL src, dst
        lea     8(\src), %rax           /* &src[1]                      */
        lea     8(\dst), %r8            /* &dst[1]                      */
        movq    %rsi, %r9
        subq    $2, %r9                 /* r9 = n-2 interior points      */
        movq    %r9, %r10
        shrq    $2, %r10                /* r10 = number of vector chunks */
        andq    $3, %r9                 /* r9  = leftover points         */
        testq   %r10, %r10
        je      .Ltail\@

        vbroadcastsd .Lthree(%rip), %ymm3

        .p2align 4
.Lvec\@:
        /* j = 0..3 : dst[i+j] = src[i-1+j] + src[i+j] + src[i+1+j]      */
        vmovupd -8(%rax), %ymm0         /* src[i-1 .. i+2]               */
        vmovupd   (%rax), %ymm1         /* src[i   .. i+3]               */
        vmovupd  8(%rax), %ymm2         /* src[i+1 .. i+4]               */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm3,  %ymm0, %ymm0
        vmovupd %ymm0,   (%r8)
        addq    $32, %rax
        addq    $32, %r8
        decq    %r10
        jne     .Lvec\@

.Ltail\@:
        testq   %r9, %r9
        je      .Lend\@
        .p2align 4
.Lsca\@:
        vmovsd  -8(%rax), %xmm0
        vaddsd    (%rax), %xmm0, %xmm0
        vaddsd   8(%rax), %xmm0, %xmm0
        vdivsd  .Lthree(%rip), %xmm0, %xmm0
        vmovsd  %xmm0,   (%r8)
        addq    $8, %rax
        addq    $8, %r8
        decq    %r9
        jne     .Lsca\@
.Lend\@:
.endm

/* ------------------------------------------------------------------ */

        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        testq   %rdi, %rdi              /* tsteps <= 0: nothing to do    */
        jle     .Ldone
        cmpq    $3, %rsi                /* n must be >= 3, be defensive  */
        jl      .Ldone

        .p2align 4
.Ltstep:
        STENCIL %rdx, %rcx              /* B[i] = (A[i-1]+A[i]+A[i+1])/3 */
        STENCIL %rcx, %rdx              /* A[i] = (B[i-1]+B[i]+B[i+1])/3 */
        decq    %rdi
        jne     .Ltstep

.Ldone:
        vzeroupper                      /* avoid SSE/AVX transition cost */
        ret
        .size   jacobi1d, .-jacobi1d

/* ------------------------------------------------------------------ */
        .section        .rodata
        .p2align 5
.Lthree:
        .double 3.0
