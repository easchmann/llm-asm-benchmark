/*
 * double nrm2(long n, const double *x);
 *
 * Computes s = sum_{i=0}^{n-1} x[i]*x[i] and returns sqrt(s).
 *
 * System V AMD64: n in %rdi, x in %rsi, result in %xmm0.
 * Uses AVX2 packed doubles (8 elements = two ymm loads per iteration),
 * a 0..7 element scalar tail, then a horizontal reduction and a scalar sqrt.
 * Leaf function: no stack frame, no callee-saved registers touched,
 * no calls to other functions.
 */

        .text
        .globl  nrm2
        .type   nrm2, @function
nrm2:
        /* V = n >> 3  (number of full 8-element blocks)  -> %rcx */
        movq    %rdi, %rcx
        shrq    $3, %rcx

        /* R = n & 7   (number of leftover elements)      -> %rdx */
        movq    %rdi, %rdx
        andq    $7,  %rdx

        /* accumulators: ymm0 = A, ymm1 = B, xmm6 = scalar tail sum */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm6, %ymm6, %ymm6

        testq   %rcx, %rcx
        jz      .Lscalar_tail

        /* Vector loop: 8 doubles per iteration; %rsi is the advancing
           element pointer.  Unaligned loads: x is only 8-byte aligned. */
.Lvec_loop:
        vmovupd (%rsi),     %ymm2      /* x[k*8 .. k*8+3]  */
        vmulpd  %ymm2, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0   /* into A           */

        vmovupd 32(%rsi),   %ymm3      /* x[k*8+4 .. k*8+7] */
        vmulpd  %ymm3, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1   /* into B           */

        addq    $64, %rsi
        decq    %rcx
        jnz     .Lvec_loop

        /* Scalar tail: elements (n & ~7) .. n-1  (0..7 of them) */
.Lscalar_tail:
        testq   %rdx, %rdx
        jz      .Lreduce

.Lsca_loop:
        vmovsd  (%rsi),     %xmm4
        vmulsd  %xmm4, %xmm4, %xmm5
        vaddsd  %xmm5, %xmm6, %xmm6
        addq    $8, %rsi
        decq    %rdx
        jnz     .Lsca_loop

        /* Horizontal reduction: (A0..A3 + B0..B3) + tail, then sqrt */
.Lreduce:
        vaddpd        %ymm1, %ymm0, %ymm0   /* A + B, lane-wise        */
        vextractf128  $1, %ymm0, %xmm1      /* top 128 bits            */
        vaddpd        %xmm1, %xmm0, %xmm0   /* two partial totals      */
        vhaddpd       %xmm0, %xmm0, %xmm0   /* full vector sum in low  */
        vaddsd        %xmm6, %xmm0, %xmm0   /* add scalar tail         */
        vsqrtsd       %xmm0, %xmm0, %xmm0   /* sqrt -> %xmm0           */

        vzeroupper
        ret

        .size   nrm2, .-nrm2

        .section .note.GNU-stack,"",@progbits
