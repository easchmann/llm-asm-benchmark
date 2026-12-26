/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 * System V AMD64 ABI:
 *   rdi = n,  xmm0 = alpha,  xmm1 = beta,  rsi = A,
 *   rdx = B,  rcx = tmp,     r8  = x,      r9  = y
 *
 * A, B are n x n row-major; tmp, x, y have n elements.
 *   tmp[i] = alpha * sum_j A[i*n+j]*x[j]      (scratch)
 *   y[i]   = beta  * sum_j B[i*n+j]*x[j] + tmp[i]
 *
 * Register usage (all caller-saved, no stack traffic):
 *   rdi : n                      r8 : base of x            r10 : x cursor
 *   rsi : cursor over A / rows   r9 : cursor over y        r11 : rows left
 *   rdx : cursor over B / rows   rcx: cursor over tmp      rax : columns left
 *   ymm0/ymm2 : A-accumulators   ymm1/ymm3 : B-accumulators
 *   ymm8/ymm9 : x lanes          ymm10..13 : temporaries
 *   xmm14 = alpha, xmm15 = beta
 */

        .text
        .globl  gesummv
        .type   gesummv, @function
        .p2align 4
gesummv:
        vmovapd %xmm0, %xmm14               /* xmm14 = alpha           */
        vmovapd %xmm1, %xmm15               /* xmm15 = beta            */
        movq    %rdi, %r11                  /* rows remaining          */

        .p2align 4
.Lrow:
        movq    %rdi, %rax                  /* columns remaining = n   */
        movq    %r8,  %r10                  /* x cursor = &x[0]        */
        vxorpd  %ymm0, %ymm0, %ymm0         /* A accumulators = 0      */
        vxorpd  %ymm1, %ymm1, %ymm1         /* B accumulators = 0      */
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        cmpq    $8, %rax
        jb      .Ltail4

        .p2align 4
.Lvec8:                                     /* 8 elements per pass     */
        vmovupd (%r10),     %ymm8           /* x[j..j+3]               */
        vmovupd 32(%r10),   %ymm9           /* x[j+4..j+7]             */
        vmulpd  (%rsi),     %ymm8, %ymm10   /* A[.]*x[.]               */
        vaddpd  %ymm10, %ymm0, %ymm0
        vmulpd  32(%rsi),   %ymm9, %ymm11
        vaddpd  %ymm11, %ymm2, %ymm2
        vmulpd  (%rdx),     %ymm8, %ymm12   /* B[.]*x[.]               */
        vaddpd  %ymm12, %ymm1, %ymm1
        vmulpd  32(%rdx),   %ymm9, %ymm13
        vaddpd  %ymm13, %ymm3, %ymm3
        addq    $64, %rsi
        addq    $64, %rdx
        addq    $64, %r10
        subq    $8, %rax
        cmpq    $8, %rax
        jae     .Lvec8

.Ltail4:
        vxorpd  %xmm10, %xmm10, %xmm10      /* scalar tail acc. A      */
        vxorpd  %xmm11, %xmm11, %xmm11      /* scalar tail acc. B      */
        cmpq    $4, %rax
        jb      .Ltail1
        vmovupd (%r10), %ymm8               /* x[j..j+3]               */
        vmulpd  (%rsi), %ymm8, %ymm12
        vaddpd  %ymm12, %ymm0, %ymm0
        vmulpd  (%rdx), %ymm8, %ymm13
        vaddpd  %ymm13, %ymm1, %ymm1
        addq    $32, %rsi
        addq    $32, %rdx
        addq    $32, %r10
        subq    $4, %rax

.Ltail1:
        testq   %rax, %rax
        jz      .Lreduce

        .p2align 4
.Lscalar:                                   /* one element per pass    */
        vmovsd  (%rsi), %xmm12
        vmulsd  (%r10), %xmm12, %xmm12
        vaddsd  %xmm12, %xmm10, %xmm10      /* sumA tail               */
        vmovsd  (%rdx), %xmm13
        vmulsd  (%r10), %xmm13, %xmm13
        vaddsd  %xmm13, %xmm11, %xmm11      /* sumB tail               */
        addq    $8, %rsi
        addq    $8, %rdx
        addq    $8, %r10
        decq    %rax
        jnz     .Lscalar

.Lreduce:
        /* sumA = reduce(ymm0) + reduce(ymm2) + tailA */
        vextractf128 $1, %ymm0, %xmm12
        vaddpd  %xmm0, %xmm12, %xmm12
        vhaddpd %xmm12, %xmm12, %xmm12      /* xmm12[0] = reduce(ymm0) */
        vextractf128 $1, %ymm2, %xmm13
        vaddpd  %xmm2, %xmm13, %xmm13
        vhaddpd %xmm13, %xmm13, %xmm13      /* xmm13[0] = reduce(ymm2) */
        vaddsd  %xmm13, %xmm12, %xmm12
        vaddsd  %xmm10, %xmm12, %xmm12      /* xmm12 = sumA            */

        /* sumB = reduce(ymm1) + reduce(ymm3) + tailB */
        vextractf128 $1, %ymm1, %xmm8
        vaddpd  %xmm1, %xmm8, %xmm8
        vhaddpd %xmm8, %xmm8, %xmm8
        vextractf128 $1, %ymm3, %xmm9
        vaddpd  %xmm3, %xmm9, %xmm9
        vhaddpd %xmm9, %xmm9, %xmm9
        vaddsd  %xmm9, %xmm8, %xmm8
        vaddsd  %xmm11, %xmm8, %xmm8        /* xmm8 = sumB             */

        /* tmp[i] = alpha*sumA ; y[i] = beta*sumB + tmp[i] */
        vmulsd  %xmm14, %xmm12, %xmm12
        vmovsd  %xmm12, (%rcx)              /* tmp[i]                  */
        vmulsd  %xmm15, %xmm8,  %xmm8
        vaddsd  %xmm12, %xmm8,  %xmm8
        vmovsd  %xmm8,  (%r9)               /* y[i]                    */

        addq    $8, %rcx
        addq    $8, %r9
        decq    %r11
        jnz     .Lrow                       /* rsi/rdx already at next rows */

        vzeroupper
        ret
        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
