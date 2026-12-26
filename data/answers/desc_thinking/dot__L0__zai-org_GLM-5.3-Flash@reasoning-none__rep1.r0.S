/*
 * double dot(long n, const double *x, const double *y)
 *
 * Computes s = 0.0; for (i = 0; i < n; i++) s += x[i] * y[i]; return s;
 *
 * Strategy: AVX 256-bit vector loop, 16 doubles per iteration with 4
 * independent accumulators, then a scalar (SSE2) loop over the remainder
 * (n % 16 elements), followed by a horizontal reduction.
 *
 * System V AMD64: n in %rdi, x in %rsi, y in %rdx, result in %xmm0.
 * No callee-saved registers are modified; no function calls.
 */

        .text
        .p2align 4
        .globl  dot
        .type   dot, @function
dot:
        xorl    %eax, %eax              /* vector index i = 0                      */

        movq    %rdi, %rcx              /* rcx = n                                 */
        andq    $-16, %rcx              /* rcx = n rounded down to multiple of 16  */

        /* four independent 4-lane double accumulators */
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7

        testq   %rcx, %rcx
        je      .Ltail                  /* n < 16: only the scalar remainder       */

        /* Main loop: process x[i .. i+15] vs y[i .. i+15] (unaligned OK) */
.Lvec:
        vmovupd    (%rsi,%rax,8),  %ymm0
        vmovupd    32(%rsi,%rax,8),%ymm1
        vmovupd    64(%rsi,%rax,8),%ymm2
        vmovupd    96(%rsi,%rax,8),%ymm3
        vmulpd     (%rdx,%rax,8),  %ymm0, %ymm0
        vmulpd     32(%rdx,%rax,8),%ymm1, %ymm1
        vmulpd     64(%rdx,%rax,8),%ymm2, %ymm2
        vmulpd     96(%rdx,%rax,8),%ymm3, %ymm3
        vaddpd     %ymm0, %ymm4, %ymm4
        vaddpd     %ymm1, %ymm5, %ymm5
        vaddpd     %ymm2, %ymm6, %ymm6
        vaddpd     %ymm3, %ymm7, %ymm7

        addq    $16, %rax
        cmpq    %rcx, %rax
        jb      .Lvec

.Ltail:
        /* Scalar remainder: elements i .. n-1 */
        movq    %rdi, %r8
        subq    %rax, %r8               /* r8 = remaining element count            */
        leaq    (%rsi,%rax,8), %rsi     /* x += i                                  */
        leaq    (%rdx,%rax,8), %rdx     /* y += i                                  */
        xorl    %eax, %eax              /* remainder index j = 0                   */
        vxorpd  %xmm8, %xmm8, %xmm8     /* scalar remainder accumulator            */
.Ltail_loop:
        vmovsd  (%rsi,%rax,8),  %xmm0
        vmulsd  (%rdx,%rax,8),  %xmm0, %xmm0
        vaddsd  %xmm0, %xmm8, %xmm8
        addq    $1, %rax
        cmpq    %r8, %rax
        jb      .Ltail_loop

        /*
         * Horizontal reduction of ymm4..7.
         * After the first vaddpd below, each xmm holds (L0+L2, L1+L3) of that
         * accumulator; summing them and vhaddpd yields the full vector total
         * in xmm0[63:0].
         */
        vextractf128 $1, %ymm4, %xmm0
        vaddpd  %xmm0, %xmm4, %xmm4
        vextractf128 $1, %ymm5, %xmm0
        vaddpd  %xmm0, %xmm5, %xmm5
        vextractf128 $1, %ymm6, %xmm0
        vaddpd  %xmm0, %xmm6, %xmm6
        vextractf128 $1, %ymm7, %xmm0
        vaddpd  %xmm0, %xmm7, %xmm7
        vaddpd  %xmm5, %xmm4, %xmm4
        vaddpd  %xmm6, %xmm4, %xmm4
        vaddpd  %xmm7, %xmm4, %xmm4
        vhaddpd %xmm4, %xmm4, %xmm0     /* total of all 16 lane sums               */

        vaddsd  %xmm8, %xmm0, %xmm0     /* add the scalar remainder                */
        vzeroupper
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
