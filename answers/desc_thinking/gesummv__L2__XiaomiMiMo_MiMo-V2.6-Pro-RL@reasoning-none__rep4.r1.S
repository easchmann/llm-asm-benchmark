/* gesummv.S */
/* void gesummv(long n, double alpha, double beta, const double *A,
 *              const double *B, double *tmp, const double *x, double *y)
 * Computes y[i] = alpha*(A*x)[i] + beta*(B*x)[i], with A,B row-major n x n.
 * Uses AVX (256-bit) + FMA for the inner dot products, scalar tail for the rest.
 */

        .text
        .globl  gesummv
        .type   gesummv, @function
        .p2align 4
gesummv:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* Reserve 16 bytes to hold alpha and beta */
        subq    $16, %rsp
        movsd   %xmm0, -48(%rbp)        /* alpha */
        movsd   %xmm1, -56(%rbp)        /* beta  */

        /*
         * Register usage:
         *   r12 = n
         *   r13 = A base
         *   r14 = B base
         *   r15 = y base
         *   r10 = x base
         *   rbx = i (row index)
         *   r8  = A row pointer
         *   r9  = B row pointer
         *   rsi = j
         *   rdx = vector limit (n & ~7)
         *   ymm8, ymm9   = vector accumulators for A row dot x
         *   ymm12, ymm13 = vector accumulators for B row dot x
         *   xmm14        = scalar accumulator for A row dot x
         *   xmm15        = scalar accumulator for B row dot x
         */

        movq    %rdi, %r12              /* n */
        movq    %rsi, %r13              /* A */
        movq    %rdx, %r14              /* B */
        movq    %r8,  %r10              /* x */
        movq    %r9,  %r15              /* y */

        xorq    %rbx, %rbx              /* i = 0 */

.Lrow:
        cmpq    %r12, %rbx
        jge     .Ldone

        /* row pointer for A and B at row i */
        movq    %rbx, %rax
        imulq   %r12, %rax              /* rax = i*n */
        leaq    (%r13,%rax,8), %r8      /* A row */
        leaq    (%r14,%rax,8), %r9      /* B row */

        /* clear accumulators */
        vxorpd  %ymm8,  %ymm8,  %ymm8
        vxorpd  %ymm9,  %ymm9,  %ymm9
        vxorpd  %ymm12, %ymm12, %ymm12
        vxorpd  %ymm13, %ymm13, %ymm13
        vxorpd  %ymm14, %ymm14, %ymm14
        vxorpd  %ymm15, %ymm15, %ymm15

        xorq    %rsi, %rsi              /* j = 0 */
        movq    %r12, %rdx              /* rdx = n */
        andq    $-8, %rdx               /* vectorizable length */
        jz      .Lsclr

        .p2align 4
.Lvec:
        /* 8 doubles of x */
        vmovupd (%r10,%rsi,8),   %ymm0
        vmovupd 32(%r10,%rsi,8), %ymm1

        /* 8 doubles of A row */
        vmovupd (%r8,%rsi,8),    %ymm2
        vmovupd 32(%r8,%rsi,8),  %ymm3

        /* 8 doubles of B row */
        vmovupd (%r9,%rsi,8),    %ymm4
        vmovupd 32(%r9,%rsi,8),  %ymm5

        vfmadd231pd %ymm0, %ymm2, %ymm8     /* A*x (first 4) */
        vfmadd231pd %ymm1, %ymm3, %ymm9     /* A*x (next 4)  */

        vfmadd231pd %ymm0, %ymm4, %ymm12    /* B*x (first 4) */
        vfmadd231pd %ymm1, %ymm5, %ymm13    /* B*x (next 4)  */

        addq    $8, %rsi
        cmpq    %rdx, %rsi
        jl      .Lvec

.Lsclr:
        cmpq    %r12, %rsi
        jge     .Lreduce

        .p2align 4
.Lsc:
        vmovsd  (%r10,%rsi,8), %xmm0
        vmovsd  (%r8,%rsi,8),  %xmm1
        vmovsd  (%r9,%rsi,8),  %xmm2
        vfmadd231sd %xmm0, %xmm1, %xmm14     /* A*x tail */
        vfmadd231sd %xmm0, %xmm2, %xmm15     /* B*x tail */
        addq    $1, %rsi
        cmpq    %r12, %rsi
        jl      .Lsc

.Lreduce:
        /* horizontal-reduce A accumulators */
        vaddpd  %ymm9,  %ymm8,  %ymm8
        vextractf128 $1, %ymm8, %xmm0
        vaddpd  %xmm0, %xmm8, %xmm0
        vmovhlps %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm14, %xmm0, %xmm0         /* xmm0 = (A*x)[i] */

        /* horizontal-reduce B accumulators */
        vaddpd  %ymm13, %ymm12, %ymm12
        vextractf128 $1, %ymm12, %xmm2
        vaddpd  %xmm2, %xmm12, %xmm2
        vmovhlps %xmm2, %xmm2, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm15, %xmm2, %xmm2         /* xmm2 = (B*x)[i] */

        /* y[i] = alpha*(A*x)[i] + beta*(B*x)[i] */
        movsd   -48(%rbp), %xmm3            /* alpha */
        movsd   -56(%rbp), %xmm4            /* beta  */
        mulsd   %xmm3, %xmm0
        mulsd   %xmm4, %xmm2
        addsd   %xmm2, %xmm0
        movsd   %xmm0, (%r15,%rbx,8)

        addq    $1, %rbx
        jmp     .Lrow

.Ldone:
        vzeroupper
        addq    $16, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   gesummv, .-gesummv
