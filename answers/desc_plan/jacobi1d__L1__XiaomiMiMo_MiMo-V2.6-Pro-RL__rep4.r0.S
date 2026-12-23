/*
 * jacobi1d(tsteps, n, A, B)
 *
 * For each of tsteps repetitions:
 *     B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for i = 1 .. n-2
 *     A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for i = 1 .. n-2
 *
 * System V AMD64 ABI:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * All memory accesses are unaligned; no alignment is assumed for A or B.
 * No callee-saved registers are touched, no stack is used, no calls are made.
 * Only AVX (VEX-encoded) instructions are used, plus `vzeroupper` at exit.
 *
 * The two sweeps share one macro-generated body; only the source/destination
 * base registers differ.
 */

        .text

/* ------------------------------------------------------------------ *
 * sweep psrc, pdst, tag
 *
 *   psrc : %reg holding the source array base
 *   pdst : %reg holding the destination array base
 *   tag  : uniquifier appended to the local labels
 *
 * Computes dst[i] = (src[i-1] + src[i] + src[i+1]) / 3 for i = 1 .. n-2
 * Uses r8, r9, r10, r11 and ymm0..ymm3 only.
 * ------------------------------------------------------------------ */
        .macro  sweep psrc, pdst, tag

        /* r8  = &src[i]      (scan pointer, starts at i = 1)      */
        /* r9  = &dst[i]      (scan pointer, starts at i = 1)      */
        /* r10 = &dst[n-1]    (exclusive end of writes)            */
        /* r11 = &dst[n-5]    (last vector chunk start)            */
        leaq    8(\psrc), %r8
        leaq    8(\pdst), %r9
        leaq    -8(\pdst,%rsi,8), %r10
        leaq    -40(\pdst,%rsi,8), %r11

        .p2align 4
.Lvec\tag:
        /* vectorise 4 outputs per iteration; legal while i <= n-5,
           so the widest read index i+4 stays <= n-1                 */
        cmpq    %r11, %r9
        ja      .Ltail\tag

        vmovupd -8(%r8), %ymm0          /* src[i-1 .. i+2] */
        vmovupd (%r8),   %ymm1          /* src[i   .. i+3] */
        vmovupd 8(%r8),  %ymm2          /* src[i+1 .. i+4] */
        vaddpd  %ymm1, %ymm0, %ymm3     /* (src[i-1] + src[i]) + ... */
        vaddpd  %ymm2, %ymm3, %ymm3     /* ... + src[i+1]            */
        vdivpd  %ymm4, %ymm3, %ymm3     /* / 3.0 (correctly rounded) */
        vmovupd %ymm3, (%r9)            /* dst[i .. i+3]             */
        addq    $32, %r8
        addq    $32, %r9
        jmp     .Lvec\tag

        .p2align 4
.Ltail\tag:
        /* scalar remainder, 0..3 elements: i <= n-2, reads <= n-1   */
        cmpq    %r10, %r9
        jae     .Lsweep\tag

        vmovsd  -8(%r8), %xmm0
        vmovsd  (%r8),   %xmm1
        vmovsd  8(%r8),  %xmm2
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        vdivsd  %xmm4, %xmm0, %xmm0     /* low lane of ymm4 = 3.0    */
        vmovsd  %xmm0, (%r9)
        addq    $8, %r8
        addq    $8, %r9
        jmp     .Ltail\tag

.Lsweep\tag:
        .endm

        .p2align 4,,15
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        /* tsteps <= 0 -> nothing to do */
        testq   %rdi, %rdi
        jle     .Ldone
        /* n < 3 -> no interior elements */
        cmpq    $3, %rsi
        jl      .Ldone

        /* ymm4 = (3.0, 3.0, 3.0, 3.0), kept for the whole run */
        vmovupd .Lthree(%rip), %ymm4

        .p2align 4
.Louter:
        sweep   %rdx, %rcx, 1           /* B[i] <- f(A)   */
        sweep   %rcx, %rdx, 2           /* A[i] <- f(B)   */
        decq    %rdi
        jnz     .Louter

.Ldone:
        vzeroupper
        ret

        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .p2align 5
.Lthree:
        .double 3.0, 3.0, 3.0, 3.0

        .section .note.GNU-stack,"",@progbits
