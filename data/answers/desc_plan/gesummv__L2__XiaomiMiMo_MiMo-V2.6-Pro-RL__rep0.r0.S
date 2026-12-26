/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 *   y[i] = alpha * (sum_j A[i*n+j]*x[j]) + beta * (sum_j B[i*n+j]*x[j])
 *
 * System V AMD64 entry state:
 *   rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = B,
 *   rcx = tmp, r8 = x, r9 = y
 *
 * Row-major matrices are traversed with walking pointers, so no
 * multiplication is ever needed to form A[i*n+j].
 */

        .text
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        pushq   %rbx                    /* callee-saved: row index */
        pushq   %r12                    /* callee-saved: n-8 limit */

        leaq    -8(%rdi), %r12          /* r12 = n-8 (signed limit, main loop) */
        leaq    -4(%rdi), %rax          /* rax = n-4 (signed limit, 4-wide tail) */
        xorl    %ebx, %ebx              /* i = 0 */

.Lrow:
        /* ---- per-row initialisation of the four SIMD accumulators ---- */
        vxorpd  %ymm8,  %ymm8,  %ymm8   /* accA0 */
        vxorpd  %ymm9,  %ymm9,  %ymm9   /* accA1 */
        vxorpd  %ymm10, %ymm10, %ymm10  /* accB0 */
        vxorpd  %ymm11, %ymm11, %ymm11  /* accB1 */
        vxorpd  %xmm12, %xmm12, %xmm12  /* scalar tail accumulator for A*x */
        vxorpd  %xmm13, %xmm13, %xmm13  /* scalar tail accumulator for B*x */

        movq    %r8, %r10               /* pX = &x[0] */
        xorl    %r11d, %r11d            /* j = 0 */
        cmpq    %r12, %r11              /* j <= n-8 ? (signed) */
        jg      .Ltail4

        .p2align 4
.Lmain:
        /* A row chunk */
        vmovupd (%rsi),         %ymm4
        vmovupd 32(%rsi),       %ymm5
        /* B row chunk */
        vmovupd (%rdx),         %ymm6
        vmovupd 32(%rdx),       %ymm7
        /* x chunk */
        vmovupd (%r10),         %ymm2
        vmovupd 32(%r10),       %ymm3

        /* accA += A * x */
        vmulpd  %ymm2, %ymm4,  %ymm14
        vaddpd  %ymm14,%ymm8,  %ymm8
        vmulpd  %ymm3, %ymm5,  %ymm15
        vaddpd  %ymm15,%ymm9,  %ymm9
        /* accB += B * x */
        vmulpd  %ymm2, %ymm6,  %ymm14
        vaddpd  %ymm14,%ymm10, %ymm10
        vmulpd  %ymm3, %ymm7,  %ymm15
        vaddpd  %ymm15,%ymm11, %ymm11

        addq    $64, %rsi
        addq    $64, %rdx
        addq    $64, %r10
        addq    $8,  %r11
        cmpq    %r12, %r11
        jle     .Lmain

.Ltail4:
        /* at most one 4-double step is possible here */
        cmpq    %rax, %r11              /* j <= n-4 ? (signed) */
        jg      .Lscalar

        vmovupd (%rsi),   %ymm4
        vmovupd (%rdx),   %ymm6
        vmovupd (%r10),   %ymm2

        vmulpd  %ymm2, %ymm4,  %ymm14
        vaddpd  %ymm14,%ymm8,  %ymm8
        vmulpd  %ymm2, %ymm6,  %ymm15
        vaddpd  %ymm15,%ymm10, %ymm10

        addq    $32, %rsi
        addq    $32, %rdx
        addq    $32, %r10
        addq    $4,  %r11

.Lscalar:
        /* remainder: at most 3 doubles */
        cmpq    %rdi, %r11              /* j < n ? */
        jge     .Lreduce

        vmovsd  (%rsi), %xmm14
        vmulsd  (%r10), %xmm14, %xmm14
        vaddsd  %xmm14,%xmm12, %xmm12
        vmovsd  (%rdx), %xmm15
        vmulsd  (%r10), %xmm15, %xmm15
        vaddsd  %xmm15,%xmm13, %xmm13

        addq    $8, %rsi
        addq    $8, %rdx
        addq    $8, %r10
        incq    %r11
        jmp     .Lscalar

.Lreduce:
        /* ---- horizontal reduction of the two dot products ---- */
        vextractf128 $1, %ymm8,  %xmm14
        vextractf128 $1, %ymm9,  %xmm15
        vaddpd  %xmm14, %xmm8,  %xmm8
        vaddpd  %xmm15, %xmm9,  %xmm9
        vaddpd  %xmm9,  %xmm8,  %xmm8      /* 2 partial sums (A) */

        vextractf128 $1, %ymm10, %xmm14
        vextractf128 $1, %ymm11, %xmm15
        vaddpd  %xmm14, %xmm10, %xmm10
        vaddpd  %xmm15, %xmm11, %xmm11
        vaddpd  %xmm11, %xmm10, %xmm10     /* 2 partial sums (B) */

        vhaddpd %xmm8,  %xmm8,  %xmm8      /* lane0 = dot product A (vector part) */
        vhaddpd %xmm10, %xmm10, %xmm10     /* lane0 = dot product B (vector part) */

        vaddsd  %xmm12, %xmm8,  %xmm8      /* + scalar tail  -> dpA */
        vaddsd  %xmm13, %xmm10, %xmm10     /* + scalar tail  -> dpB */

        /* ---- store tmp[i] = dpA, y[i] = alpha*dpA + beta*dpB ---- */
        vmovsd  %xmm8, (%rcx)
        vmulsd  %xmm0, %xmm8,  %xmm14      /* alpha * dpA */
        vmulsd  %xmm1, %xmm10, %xmm15      /* beta  * dpB */
        vaddsd  %xmm15, %xmm14, %xmm14
        vmovsd  %xmm14, (%r9)

        addq    $8, %rcx                   /* tmp++ */
        addq    $8, %r9                    /* y++   */
        incq    %rbx                       /* i++   */
        cmpq    %rdi, %rbx
        jl      .Lrow

        popq    %r12
        popq    %rbx
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
