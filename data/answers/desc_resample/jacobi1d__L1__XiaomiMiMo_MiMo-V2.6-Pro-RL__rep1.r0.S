/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64 ABI:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Repeat tsteps times:
 *     B[i] = (A[i-1] + A[i] + A[i+1]) / 3    for i = 1 .. n-2
 *     A[i] = (B[i-1] + B[i] + B[i+1]) / 3    for i = 1 .. n-2
 *
 * A[0], A[n-1], B[0], B[n-1] are read but never written.
 *
 * Each sweep is identical in shape, so we simply run 2*tsteps sweeps with
 * the source/destination roles alternate (rax/src in rdx, dst in rcx,
 * swapped after every sweep).
 *
 * Floating point order per element is exactly
 *      ((s[i-1] + s[i]) + s[i+1]) / 3.0
 * (lane-wise in the SIMD code), matching a straightforward C evaluation.
 */

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function

        .p2align 4
jacobi1d:
        /* --- guard the degenerate cases ------------------------------- */
        testq   %rdi, %rdi              /* tsteps <= 0 -> nothing to do */
        jle     .Ldone
        cmpq    $3, %rsi                /* n < 3 -> nothing to do       */
        jl      .Ldone

        leaq    -2(%rsi), %rsi          /* rsi = count = n - 2  (>= 1)  */
        leaq    (%rdi,%rdi), %r10       /* r10 = 2 * tsteps  (sweeps)   */

        /* ymm15 = 3.0,3.0,3.0,3.0  (AVX only: no AVX2 broadcast needed) */
        vmovddup    .LC0(%rip), %xmm15
        vinsertf128 $1, %xmm15, %ymm15, %ymm15

        /* rdx = src, rcx = dst  (swapped after every sweep)             */
        .p2align 4
.Lsweep:
        movq    %rsi, %rax              /* remaining elements           */
        leaq    8(%rdx), %r8            /* r8  = &src[1]  (running)     */
        leaq    8(%rcx), %r9            /* r9  = &dst[1]  (running)     */

        cmpq    $8, %rax
        jb      .Ldo4

        /* ---- 8 elements per iteration -------------------------------- */
        .p2align 4
.Ldo8:
        vmovupd -8(%r8), %ymm0          /* src[i-1 .. i+2] */
        vmovupd  0(%r8), %ymm1          /* src[i   .. i+3] */
        vmovupd  8(%r8), %ymm2          /* src[i+1 .. i+4] */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, 0(%r9)           /* dst[i   .. i+3] */

        vmovupd 24(%r8), %ymm3          /* src[i+3 .. i+6] */
        vmovupd 32(%r8), %ymm4          /* src[i+4 .. i+7] */
        vmovupd 40(%r8), %ymm5          /* src[i+5 .. i+8] */
        vaddpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm5, %ymm3, %ymm3
        vdivpd  %ymm15, %ymm3, %ymm3
        vmovupd %ymm3, 32(%r9)          /* dst[i+4 .. i+7] */

        addq    $64, %r8
        addq    $64, %r9
        subq    $8, %rax
        cmpq    $8, %rax
        jae     .Ldo8

        /* ---- one 4-element block if at least 4 left ------------------ */
.Ldo4:
        cmpq    $4, %rax
        jb      .Lscalar
        vmovupd -8(%r8), %ymm0
        vmovupd  0(%r8), %ymm1
        vmovupd  8(%r8), %ymm2
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, 0(%r9)
        addq    $32, %r8
        addq    $32, %r9
        subq    $4, %rax

        /* ---- scalar tail (0..3 elements) ----------------------------- */
.Lscalar:
        testq   %rax, %rax
        jz      .Lswap
.Lscalar1:
        vmovsd  -8(%r8), %xmm0          /* src[i-1] */
        vaddsd   0(%r8), %xmm0, %xmm0   /* + src[i]   */
        vaddsd   8(%r8), %xmm0, %xmm0   /* + src[i+1] */
        vdivsd   %xmm15, %xmm0, %xmm0   /* / 3.0      */
        vmovsd   %xmm0, 0(%r9)          /* dst[i]     */
        addq    $8, %r8
        addq    $8, %r9
        decq    %rax
        jnz     .Lscalar1

        /* ---- next sweep: swap source and destination ----------------- */
.Lswap:
        xchgq   %rdx, %rcx
        decq    %r10
        jnz     .Lsweep

.Ldone:
        vzeroupper
        ret

        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .p2align 3
.LC0:
        .double 3.0

        .section .note.GNU-stack,"",@progbits
