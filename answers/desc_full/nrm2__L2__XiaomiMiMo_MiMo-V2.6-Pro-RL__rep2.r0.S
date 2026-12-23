/* nrm2.asm
 *
 * double nrm2(long n, const double *x);
 *
 * Computes the Euclidean norm  ||x||_2 = sqrt( sum_{i<n} x[i]^2 ).
 *
 * System V AMD64 ABI:
 *      %rdi = n (long)
 *      %rsi = x (const double *)
 *      result returned in %xmm0
 *
 * Implementation:
 *   - 8 independent 256-bit (AVX2) accumulators process 32 doubles per
 *     iteration: 8 loads, 8 squares, 8 adds.  The separate accumulators
 *     shorten each serial addition chain, which improves both throughput and
 *     accuracy compared to a single running sum.
 *   - The remainder n % 32 is finished with a 4-wide vector loop and a scalar
 *     loop (the scalar part of the sum lives in %xmm8 so that no VEX-encoded
 *     scalar op destroys the vector partial sums).
 *   - Finally all partial sums are combined with a horizontal tree, the
 *     scalar tail sum is added, and the square root is taken.
 *
 * Only SSE2/AVX/AVX2 instructions are used; no external calls are made.
 */

        .text
        .p2align 6
        .globl  nrm2
        .type   nrm2, @function
nrm2:
        /* defensive: n <= 0 -> 0.0 (spec guarantees n >= 1) */
        testq   %rdi, %rdi
        jle     .Lzero

        /* zero the eight vector accumulators */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7

        /* main loop: 32 elements = 256 bytes per iteration */
        movq    %rdi, %rcx
        shrq    $5, %rcx                /* number of 32-element blocks */
        jz      .Ltail4

        .p2align 4
.Lloop32:
        vmovupd (%rsi),          %ymm8
        vmovupd 32(%rsi),        %ymm9
        vmovupd 64(%rsi),        %ymm10
        vmovupd 96(%rsi),        %ymm11
        vmovupd 128(%rsi),       %ymm12
        vmovupd 160(%rsi),       %ymm13
        vmovupd 192(%rsi),       %ymm14
        vmovupd 224(%rsi),       %ymm15
        addq    $256, %rsi

        vmulpd  %ymm8,  %ymm8,  %ymm8
        vmulpd  %ymm9,  %ymm9,  %ymm9
        vmulpd  %ymm10, %ymm10, %ymm10
        vmulpd  %ymm11, %ymm11, %ymm11
        vmulpd  %ymm12, %ymm12, %ymm12
        vmulpd  %ymm13, %ymm13, %ymm13
        vmulpd  %ymm14, %ymm14, %ymm14
        vmulpd  %ymm15, %ymm15, %ymm15

        vaddpd  %ymm8,  %ymm0,  %ymm0
        vaddpd  %ymm9,  %ymm1,  %ymm1
        vaddpd  %ymm10, %ymm2,  %ymm2
        vaddpd  %ymm11, %ymm3,  %ymm3
        vaddpd  %ymm12, %ymm4,  %ymm4
        vaddpd  %ymm13, %ymm5,  %ymm5
        vaddpd  %ymm14, %ymm6,  %ymm6
        vaddpd  %ymm15, %ymm7,  %ymm7

        decq    %rcx
        jnz     .Lloop32

        /* 4-wide loop for (n % 31 ...) i.e. up to 7 vectors */
.Ltail4:
        movq    %rdi, %rcx
        andq    $31, %rcx
        shrq    $2, %rcx                /* number of 4-element blocks */
        jz      .Ltail1

        .p2align 4
.Lloop4:
        vmovupd (%rsi), %ymm8
        addq    $32, %rsi
        vmulpd  %ymm8, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm0, %ymm0
        decq    %rcx
        jnz     .Lloop4

        /* scalar tail: n & 3 elements, accumulated in %xmm8 */
.Ltail1:
        vxorpd  %xmm8, %xmm8, %xmm8
        movq    %rdi, %rcx
        andq    $3, %rcx
        jz      .Lreduce

        .p2align 4
.Lloop1:
        vmovsd  (%rsi), %xmm9
        addq    $8, %rsi
        vmulsd  %xmm9, %xmm9, %xmm9
        vaddsd  %xmm9, %xmm8, %xmm8
        decq    %rcx
        jnz     .Lloop1

        /* horizontal reduction of the eight partial sums */
.Lreduce:
        vextractf128 $1, %ymm0, %xmm9
        vextractf128 $1, %ymm1, %xmm10
        vextractf128 $1, %ymm2, %xmm11
        vextractf128 $1, %ymm3, %xmm12
        vaddpd  %xmm9,  %xmm0, %xmm0
        vaddpd  %xmm10, %xmm1, %xmm1
        vaddpd  %xmm11, %xmm2, %xmm2
        vaddpd  %xmm12, %xmm3, %xmm3

        vextractf128 $1, %ymm4, %xmm9
        vextractf128 $1, %ymm5, %xmm10
        vextractf128 $1, %ymm6, %xmm11
        vextractf128 $1, %ymm7, %xmm12
        vaddpd  %xmm9,  %xmm4, %xmm4
        vaddpd  %xmm10, %xmm5, %xmm5
        vaddpd  %xmm11, %xmm6, %xmm6
        vaddpd  %xmm12, %xmm7, %xmm7

        vaddpd  %xmm1, %xmm0, %xmm0
        vaddpd  %xmm3, %xmm2, %xmm2
        vaddpd  %xmm5, %xmm4, %xmm4
        vaddpd  %xmm7, %xmm6, %xmm6
        vaddpd  %xmm2, %xmm0, %xmm0
        vaddpd  %xmm6, %xmm4, %xmm4
        vaddpd  %xmm4, %xmm0, %xmm0

        vhaddpd %xmm0, %xmm0, %xmm0     /* sum both remaining lanes */
        vaddsd  %xmm8, %xmm0, %xmm0     /* add scalar tail sum */
        vsqrtsd %xmm0, %xmm0, %xmm0     /* sqrt(sum of squares) */
        vzeroupper
        ret

.Lzero:
        vxorpd  %xmm0, %xmm0, %xmm0
        vzeroupper
        ret

        .size   nrm2, .-nrm2

        .section .note.GNU-stack,"",@progbits
