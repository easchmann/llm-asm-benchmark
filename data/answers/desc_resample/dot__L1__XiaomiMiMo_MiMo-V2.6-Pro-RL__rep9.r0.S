/*
 * double dot(long n, const double *x, const double *y);
 *
 * x86-64 Linux, System V ABI (rdi = n, rsi = x, rdx = y, result in xmm0).
 * GNU assembler, AT&T syntax.  Uses AVX2 (256-bit) with 4x unrolling,
 * then a 4-wide vector loop, then a scalar tail.  No external calls.
 *
 * Note: the sums are accumulated with several independent accumulators
 * (needed for throughput), so the floating-point summation order differs
 * slightly from a naive sequential left-to-right loop.
 */

        .text
        .globl  dot
        .type   dot, @function
        .p2align 4
dot:
        movq    %rdi, %rcx              /* rcx = remaining element count  */
        movq    %rsi, %rax              /* rax = pointer to x[i]          */
                                        /* rdx already = pointer to y[i]  */

        /* Four independent 256-bit accumulators (better ILP/throughput) */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %xmm5, %xmm5, %xmm5     /* scalar tail accumulator        */

        cmpq    $16, %rcx
        jb      .Lvec4

        .p2align 4
.Lloop16:                               /* main loop: 16 doubles / pass   */
        vmovupd 0(%rax),   %ymm8
        vmovupd 32(%rax),  %ymm9
        vmovupd 64(%rax),  %ymm10
        vmovupd 96(%rax),  %ymm11
        vmovupd 0(%rdx),   %ymm12
        vmovupd 32(%rdx),  %ymm13
        vmovupd 64(%rdx),  %ymm14
        vmovupd 96(%rdx),  %ymm15

        vmulpd  %ymm12, %ymm8,  %ymm8
        vmulpd  %ymm13, %ymm9,  %ymm9
        vmulpd  %ymm14, %ymm10, %ymm10
        vmulpd  %ymm15, %ymm11, %ymm11

        vaddpd  %ymm8,  %ymm0, %ymm0
        vaddpd  %ymm9,  %ymm1, %ymm1
        vaddpd  %ymm10, %ymm2, %ymm2
        vaddpd  %ymm11, %ymm3, %ymm3

        addq    $128, %rax
        addq    $128, %rdx
        subq    $16,  %rcx
        cmpq    $16,  %rcx
        jae     .Lloop16

        .p2align 4
.Lvec4:                                 /* 4 doubles at a time            */
        cmpq    $4, %rcx
        jb      .Lscalar_tail
        .p2align 4
.Lloop4:
        vmovupd (%rax), %ymm8
        vmovupd (%rdx), %ymm9
        vmulpd  %ymm9, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm0, %ymm0
        addq    $32, %rax
        addq    $32, %rdx
        subq    $4,  %rcx
        cmpq    $4,  %rcx
        jae     .Lloop4

        .p2align 4
.Lscalar_tail:                          /* at most 3 elements left        */
        testq   %rcx, %rcx
        jz      .Lreduce
        .p2align 4
.Lloop1:
        vmovsd  (%rax), %xmm8
        vmovsd  (%rdx), %xmm9
        vmulsd  %xmm9, %xmm8, %xmm8
        vaddsd  %xmm8, %xmm5, %xmm5
        addq    $8, %rax
        addq    $8, %rdx
        decq    %rcx
        jnz     .Lloop1

.Lreduce:                               /* horizontal reduction to scalar */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm8   /* sum the two 128-bit halves     */
        vaddpd  %xmm8, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0     /* both lanes = total             */
        vaddsd  %xmm5, %xmm0, %xmm0     /* add scalar tail accumulator    */
        vzeroupper
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
