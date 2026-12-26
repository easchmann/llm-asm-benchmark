/*
 * gesummv.S -- x86-64 AVX implementation of
 *
 *   void gesummv(long n, double alpha, double beta,
 *                const double *A, const double *B,
 *                double *tmp, const double *x, double *y)
 *
 *   y = alpha * A * x + beta * B * x
 *
 * A and B are n x n matrices in row-major order, x/tmp/y are length n.
 * tmp is only scratch space and its contents are not required afterwards.
 *
 * System V AMD64 ABI:
 *   rdi = n, xmm0 = alpha, xmm1 = beta
 *   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
 */

        .text
        .globl  gesummv
        .type   gesummv, @function
        .p2align 4
gesummv:
        leaq    (%r8,%rdi,8), %rax          /* rax = &x[n]  (every row stops here) */
        movq    %rdi, %r10                  /* rows remaining                     */

        .p2align 4
.Lrow:
        movq    %rdi, %rcx
        shrq    $3, %rcx                    /* full 8-element blocks per row      */
        movq    %r8, %r11                   /* reader into x                      */

        vxorpd  %ymm2, %ymm2, %ymm2        /* sum A*x partials 0,1               */
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4        /* sum B*x partials 0,1               */
        vxorpd  %ymm5, %ymm5, %ymm5

        testq   %rcx, %rcx
        jz      .Ltail

        .p2align 4
.Lvec:                                          /* 8 columns per iteration        */
        vmovupd (%rsi), %ymm6
        vmovupd 32(%rsi), %ymm7
        vmovupd (%r11), %ymm8
        vmovupd 32(%r11), %ymm9
        vmulpd  %ymm8, %ymm6, %ymm6
        vmulpd  %ymm9, %ymm7, %ymm7
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        vmovupd (%rdx), %ymm10
        vmovupd 32(%rdx), %ymm11
        vmulpd  %ymm8, %ymm10, %ymm10
        vmulpd  %ymm9, %ymm11, %ymm11
        vaddpd  %ymm10, %ymm4, %ymm4
        vaddpd  %ymm11, %ymm5, %ymm5
        addq    $64, %rsi
        addq    $64, %rdx
        addq    $64, %r11
        decq    %rcx
        jnz     .Lvec

.Ltail:                                         /* 0 .. 7 leftover columns        */
        vxorpd  %xmm12, %xmm12, %xmm12
        vxorpd  %xmm13, %xmm13, %xmm13

        .p2align 4
.Lscal:
        cmpq    %rax, %r11
        je      .Lreduce
        vmovsd  (%rsi), %xmm6
        vmovsd  (%r11), %xmm7
        vmovsd  (%rdx), %xmm8
        vmulsd  %xmm7, %xmm6, %xmm6
        vmulsd  %xmm7, %xmm8, %xmm8
        vaddsd  %xmm6, %xmm12, %xmm12
        vaddsd  %xmm8, %xmm13, %xmm13
        addq    $8, %rsi
        addq    $8, %rdx
        addq    $8, %r11
        jmp     .Lscal

.Lreduce:                                       /* horizontal sum of both dots    */
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm5, %ymm4, %ymm4
        vhaddpd %ymm2, %ymm2, %ymm2
        vhaddpd %ymm4, %ymm4, %ymm4
        vextractf128 $1, %ymm2, %xmm6
        vextractf128 $1, %ymm4, %xmm8
        vaddsd  %xmm6, %xmm2, %xmm2            /* total = sum(A row * x)         */
        vaddsd  %xmm8, %xmm4, %xmm4            /* total = sum(B row * x)         */
        vaddsd  %xmm12, %xmm2, %xmm2            /* add scalar tail parts          */
        vaddsd  %xmm13, %xmm4, %xmm4

        vmulsd  %xmm0, %xmm2, %xmm2             /* alpha * (A x)[i]               */
        vmulsd  %xmm1, %xmm4, %xmm4             /* beta  * (B x)[i]               */
        vaddsd  %xmm4, %xmm2, %xmm2
        vmovsd  %xmm2, (%r9)

        addq    $8, %r9
        leaq    (%rsi,%rdi,8), %rsi            /* next row of A                  */
        leaq    (%rdx,%rdi,8), %rdx            /* next row of B                  */
        decq    %r10
        jnz     .Lrow

        vzeroupper
        ret
        .size   gesummv, .-gesummv
