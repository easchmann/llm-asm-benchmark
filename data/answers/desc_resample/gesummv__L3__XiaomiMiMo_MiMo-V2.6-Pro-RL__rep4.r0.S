/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 * System V AMD64 ABI:
 *      n : %rdi        alpha : %xmm0     beta  : %xmm1
 *      A : %rsi        B     : %rdx      tmp   : %rcx
 *      x : %r8         y     : %r9
 *
 * Computes, for i = 0 .. n-1,
 *      y[i] = alpha * sum_j A[i*n+j]*x[j] + beta * sum_j B[i*n+j]*x[j]
 *
 * The inner loops are vectorised over j (row-major contiguous) with AVX/AVX2
 * using 4 independent accumulators per matrix and 4-wide (16 double) unrolled
 * blocks.  Scalar tails are accumulated separately and folded in afterwards.
 * (tmp is allowed to be used as scratch but does not have to be written.)
 *
 * GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention.
 */

        .text
        .globl  gesummv
        .type   gesummv, @function
        .p2align 5
gesummv:
        pushq   %rbx                    /* %rbx is used as the x pointer */

        testq   %rdi, %rdi
        jle     .Ldone

        vbroadcastsd %xmm0, %ymm14      /* ymm14 = alpha */
        vbroadcastsd %xmm1, %ymm15      /* ymm15 = beta  */

        movq    %rdi, %rax              /* rows remaining */
        .p2align 4
.Lrow:
        movq    %rsi, %r10              /* pointer into the A row */
        movq    %rdx, %rcx              /* pointer into the B row */
        movq    %r8,  %rbx              /* pointer into x         */
        movq    %rdi, %r11              /* columns remaining      */

        /* 8 independent vector accumulators */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7

        cmpq    $16, %r11
        jb      .Llt16

        /* ---- main loop: 16 columns per iteration ---------------- */
        .p2align 4
.Lvec16:
        vmovupd (%rbx),    %ymm8
        vmovupd 32(%rbx),  %ymm9
        vmovupd 64(%rbx),  %ymm10
        vmovupd 96(%rbx),  %ymm11

        vmulpd  (%r10),    %ymm8,  %ymm12
        vaddpd  %ymm12,    %ymm0,  %ymm0
        vmulpd  (%rcx),    %ymm8,  %ymm13
        vaddpd  %ymm13,    %ymm4,  %ymm4

        vmulpd  32(%r10),  %ymm9,  %ymm12
        vaddpd  %ymm12,    %ymm1,  %ymm1
        vmulpd  32(%rcx),  %ymm9,  %ymm13
        vaddpd  %ymm13,    %ymm5,  %ymm5

        vmulpd  64(%r10),  %ymm10, %ymm12
        vaddpd  %ymm12,    %ymm2,  %ymm2
        vmulpd  64(%rcx),  %ymm10, %ymm13
        vaddpd  %ymm13,    %ymm6,  %ymm6

        vmulpd  96(%r10),  %ymm11, %ymm12
        vaddpd  %ymm12,    %ymm3,  %ymm3
        vmulpd  96(%rcx),  %ymm11, %ymm13
        vaddpd  %ymm13,    %ymm7,  %ymm7

        addq    $128, %r10
        addq    $128, %rcx
        addq    $128, %rbx
        subq    $16,  %r11
        cmpq    $16,  %r11
        jae     .Lvec16

.Llt16:
        cmpq    $4, %r11
        jb      .Ltail

        /* ---- 4 columns per iteration ---------------------------- */
        .p2align 4
.Lvec4:
        vmovupd (%rbx),    %ymm8
        vmulpd  (%r10),    %ymm8,  %ymm12
        vaddpd  %ymm12,    %ymm0,  %ymm0
        vmulpd  (%rcx),    %ymm8,  %ymm13
        vaddpd  %ymm13,    %ymm4,  %ymm4

        addq    $32, %r10
        addq    $32, %rcx
        addq    $32, %rbx
        subq    $4,  %r11
        cmpq    $4,  %r11
        jae     .Lvec4

.Ltail:
        testq   %r11, %r11
        jz      .Lreduce

        /* ---- scalar tail (1..3 columns) ------------------------- */
        vxorpd  %ymm12, %ymm12, %ymm12
        vxorpd  %ymm13, %ymm13, %ymm13
        .p2align 4
.Lscalar:
        vmovsd  (%rbx), %xmm8
        vmulsd  (%r10), %xmm8, %xmm9
        vaddsd  %xmm9,  %xmm12, %xmm12
        vmulsd  (%rcx), %xmm8, %xmm9
        vaddsd  %xmm9,  %xmm13, %xmm13

        addq    $8, %r10
        addq    $8, %rcx
        addq    $8, %rbx
        decq    %r11
        jnz     .Lscalar

        vaddpd  %ymm12, %ymm0, %ymm0
        vaddpd  %ymm13, %ymm4, %ymm4

        /* ---- reduce partials and store y[i] --------------------- */
.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0       /* sumA partials */
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        vaddpd  %ymm5, %ymm4, %ymm4       /* sumB partials */
        vaddpd  %ymm7, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm4, %ymm4

        vextractf128 $1,   %ymm0, %xmm2
        vaddpd  %xmm2, %xmm0, %xmm0        /* [s0, s1] */
        vunpckhpd %xmm0, %xmm0, %xmm2      /* [s1, s1] */
        vaddsd  %xmm2, %xmm0, %xmm0        /* xmm0 = sumA */

        vextractf128 $1,   %ymm4, %xmm3
        vaddpd  %xmm3, %xmm4, %xmm4        /* [t0, t1] */
        vunpckhpd %xmm4, %xmm4, %xmm3      /* [t1, t1] */
        vaddsd  %xmm3, %xmm4, %xmm3        /* xmm3 = sumB */

        vmulsd  %xmm14, %xmm0, %xmm0       /* alpha * sumA */
        vmulsd  %xmm15, %xmm3, %xmm3       /* beta  * sumB */
        vaddsd  %xmm3,  %xmm0, %xmm0
        vmovsd  %xmm0, (%r9)

        leaq    (%rsi,%rdi,8), %rsi        /* next A row */
        leaq    (%rdx,%rdi,8), %rdx        /* next B row */
        addq    $8, %r9                    /* next y element */
        decq    %rax
        jnz     .Lrow

.Ldone:
        popq    %rbx
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
