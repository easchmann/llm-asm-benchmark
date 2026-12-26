/*
 * void gesummv(long n, double alpha, double beta, const double *A,
 *              const double *B, double *tmp, const double *x, double *y)
 *
 * Computes for every i in [0, n):
 *
 *     y[i] = alpha * sum_j A[i*n+j] * x[j]
 *                + beta  * sum_j B[i*n+j] * x[j]
 *
 * A, B are n x n row-major.  tmp is scratch (unused here), y is output.
 *
 * System V AMD64 argument registers:
 *     rdi = n            (64-bit, >= 1)
 *     xmm0 = alpha       xmm1 = beta
 *     rsi = A            rdx = B
 *     rcx = tmp          (scratch, may be clobbered)
 *     r8  = x            r9  = y
 *
 * Register map inside the loop:
 *     xmm14 = alpha, xmm15 = beta
 *     ymm6..ymm9   partial sums of A*x   (4 lanes each, 16 j's per pass)
 *     ymm10..ymm13 partial sums of B*x
 *     xmm3, xmm4   scalar-tail accumulators (A*x and B*x)
 *     ymm0, ymm1, ymm2  temporaries
 *     r10 = 8*n (row stride), r11 = rows left, rcx = j, rax = limits
 *
 * Only caller-saved registers are used; no calls, no AVX-512, no FMA.
 */

        .text
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        testq   %rdi, %rdi
        jle     .Lexit

        vmovapd %xmm0, %xmm14                   /* keep alpha  */
        vmovapd %xmm1, %xmm15                   /* keep beta   */
        leaq    0(,%rdi,8), %r10                /* bytes per row */
        movq    %rdi, %r11                      /* rows remaining */

        .p2align 4
.Lrow:
        /* clear 8 vector accumulators + 2 scalar tail accumulators */
        vxorpd  %ymm6,  %ymm6,  %ymm6
        vxorpd  %ymm7,  %ymm7,  %ymm7
        vxorpd  %ymm8,  %ymm8,  %ymm8
        vxorpd  %ymm9,  %ymm9,  %ymm9
        vxorpd  %ymm10, %ymm10, %ymm10
        vxorpd  %ymm11, %ymm11, %ymm11
        vxorpd  %ymm12, %ymm12, %ymm12
        vxorpd  %ymm13, %ymm13, %ymm13
        vxorpd  %ymm3,  %ymm3,  %ymm3
        vxorpd  %ymm4,  %ymm4,  %ymm4

        xorq    %rcx, %rcx                      /* j = 0 */
        movq    %rdi, %rax
        andq    $-16, %rax                      /* limit of the 16-wide loop */
        testq   %rax, %rax
        jz      .Lv4

        .p2align 4
.Lv16:                                          /* 16 j's per iteration */
        vmovupd       (%r8,%rcx,8),   %ymm0             /* x[j..j+3]   */
        vmovupd       (%rsi,%rcx,8),  %ymm1             /* A[i][...]   */
        vmulpd        %ymm0, %ymm1, %ymm1
        vaddpd        %ymm1, %ymm6, %ymm6
        vmovupd       (%rdx,%rcx,8),  %ymm1             /* B[i][...]   */
        vmulpd        %ymm0, %ymm1, %ymm1
        vaddpd        %ymm1, %ymm10,%ymm10

        vmovupd       32(%r8,%rcx,8),  %ymm0
        vmovupd       32(%rsi,%rcx,8), %ymm1
        vmulpd        %ymm0, %ymm1, %ymm1
        vaddpd        %ymm1, %ymm7, %ymm7
        vmovupd       32(%rdx,%rcx,8), %ymm1
        vmulpd        %ymm0, %ymm1, %ymm1
        vaddpd        %ymm1, %ymm11,%ymm11

        vmovupd       64(%r8,%rcx,8),  %ymm0
        vmovupd       64(%rsi,%rcx,8), %ymm1
        vmulpd        %ymm0, %ymm1, %ymm1
        vaddpd        %ymm1, %ymm8, %ymm8
        vmovupd       64(%rdx,%rcx,8), %ymm1
        vmulpd        %ymm0, %ymm1, %ymm1
        vaddpd        %ymm1, %ymm12,%ymm12

        vmovupd       96(%r8,%rcx,8),  %ymm0
        vmovupd       96(%rsi,%rcx,8), %ymm1
        vmulpd        %ymm0, %ymm1, %ymm1
        vaddpd        %ymm1, %ymm9, %ymm9
        vmovupd       96(%rdx,%rcx,8), %ymm1
        vmulpd        %ymm0, %ymm1, %ymm1
        vaddpd        %ymm1, %ymm13,%ymm13

        addq    $16, %rcx
        cmpq    %rax, %rcx
        jb      .Lv16

.Lv4:                                           /* remaining groups of 4 */
        movq    %rdi, %rax
        subq    %rcx, %rax
        cmpq    $4, %rax
        jb      .Lscalar

        vmovupd       (%r8,%rcx,8),  %ymm0
        vmovupd       (%rsi,%rcx,8), %ymm1
        vmulpd        %ymm0, %ymm1, %ymm1
        vaddpd        %ymm1, %ymm6, %ymm6
        vmovupd       (%rdx,%rcx,8), %ymm1
        vmulpd        %ymm0, %ymm1, %ymm1
        vaddpd        %ymm1, %ymm10,%ymm10

        addq    $4, %rcx
        jmp     .Lv4

.Lscalar:                                       /* 0..3 leftover elements */
        cmpq    %rdi, %rcx
        jae     .Lreduce

        vmovsd       (%r8,%rcx,8), %xmm0
        vmulsd       (%rsi,%rcx,8), %xmm0, %xmm1
        vaddsd       %xmm1, %xmm3, %xmm3
        vmulsd       (%rdx,%rcx,8), %xmm0, %xmm1
        vaddsd       %xmm1, %xmm4, %xmm4

        incq    %rcx
        jmp     .Lscalar

.Lreduce:
        /* horizontal sum of the A*x partials  -> xmm6 */
        vaddpd        %ymm7,  %ymm6,  %ymm6
        vaddpd        %ymm9,  %ymm8,  %ymm8
        vaddpd        %ymm8,  %ymm6,  %ymm6
        vextractf128  $1, %ymm6, %xmm5
        vaddpd        %xmm5, %xmm6, %xmm6
        vunpckhpd     %xmm6, %xmm6, %xmm5
        vaddsd        %xmm5, %xmm6, %xmm6
        vaddsd        %xmm3, %xmm6, %xmm6      /* + scalar tail */
        vmulsd        %xmm14, %xmm6, %xmm6     /* alpha * (A x)_i */

        /* horizontal sum of the B*x partials  -> xmm10 */
        vaddpd        %ymm11, %ymm10, %ymm10
        vaddpd        %ymm13, %ymm12, %ymm12
        vaddpd        %ymm12, %ymm10, %ymm10
        vextractf128  $1, %ymm10, %xmm5
        vaddpd        %xmm5, %xmm10, %xmm10
        vunpckhpd     %xmm10, %xmm10, %xmm5
        vaddsd        %xmm5, %xmm10, %xmm10
        vaddsd        %xmm4, %xmm10, %xmm10    /* + scalar tail */
        vmulsd        %xmm15, %xmm10, %xmm10   /* beta * (B x)_i */

        vaddsd        %xmm10, %xmm6, %xmm6     /* y[i] */
        vmovsd        %xmm6, (%r9)

        addq    $8, %r9                         /* next y element */
        addq    %r10, %rsi                      /* next A row */
        addq    %r10, %rdx                      /* next B row */
        decq    %r11
        jnz     .Lrow

.Lexit:
        vzeroupper
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
