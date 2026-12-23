/*
 * double nrm2(long n, const double *x)
 *     returns sqrt( x[0]^2 + x[1]^2 + ... + x[n-1]^2 )
 *
 * x86-64, Linux, System V ABI, GNU assembler (AT&T syntax).
 * Uses SSE2 / AVX / AVX2 only (no FMA, no AVX-512).
 * Calls no other function; sqrt is done with the sqrtsd instruction.
 *
 * Strategy:
 *   - 8 separate 4-lane (ymm) accumulators over blocks of 32 doubles
 *   - tail handled with 16 / 8 / 4 / 2 / 1 element chunks
 *   - all tail contributions are added with full ymm-width vaddpd;
 *     128-bit VEX ops zero the upper 128 bits of their destination, so
 *     the unused lanes are exactly 0.0 and add nothing.
 *   - final tree reduction of the 8 accumulators, then the 4 lanes,
 *     then sqrt.
 */

        .text
        .globl  nrm2
        .type   nrm2, @function
        .p2align 4

nrm2:
        testq   %rdi, %rdi                     # n <= 0 (not expected): return 0.0
        jle     .Lzero

        /* rdi = remaining element count, rsi = current pointer */

        vxorpd  %ymm0,  %ymm0,  %ymm0          # accumulators (8 x 4 doubles)
        vxorpd  %ymm1,  %ymm1,  %ymm1
        vxorpd  %ymm2,  %ymm2,  %ymm2
        vxorpd  %ymm3,  %ymm3,  %ymm3
        vxorpd  %ymm4,  %ymm4,  %ymm4
        vxorpd  %ymm5,  %ymm5,  %ymm5
        vxorpd  %ymm6,  %ymm6,  %ymm6
        vxorpd  %ymm7,  %ymm7,  %ymm7

        cmpq    $32, %rdi
        jb      .Lrest16

        .p2align 4
.Lloop32:
        vmovupd    0(%rsi), %ymm8              # load 32 doubles
        vmovupd   32(%rsi), %ymm9
        vmovupd   64(%rsi), %ymm10
        vmovupd   96(%rsi), %ymm11
        vmovupd  128(%rsi), %ymm12
        vmovupd  160(%rsi), %ymm13
        vmovupd  192(%rsi), %ymm14
        vmovupd  224(%rsi), %ymm15

        vmulpd    %ymm8,   %ymm8,   %ymm8      # square
        vmulpd    %ymm9,   %ymm9,   %ymm9
        vmulpd   %ymm10,  %ymm10,  %ymm10
        vmulpd   %ymm11,  %ymm11,  %ymm11
        vmulpd   %ymm12,  %ymm12,  %ymm12
        vmulpd   %ymm13,  %ymm13,  %ymm13
        vmulpd   %ymm14,  %ymm14,  %ymm14
        vmulpd   %ymm15,  %ymm15,  %ymm15

        vaddpd    %ymm8,   %ymm0,   %ymm0      # accumulate
        vaddpd    %ymm9,   %ymm1,   %ymm1
        vaddpd   %ymm10,   %ymm2,   %ymm2
        vaddpd   %ymm11,   %ymm3,   %ymm3
        vaddpd   %ymm12,   %ymm4,   %ymm4
        vaddpd   %ymm13,   %ymm5,   %ymm5
        vaddpd   %ymm14,   %ymm6,   %ymm6
        vaddpd   %ymm15,   %ymm7,   %ymm7

        addq    $256, %rsi
        subq    $32,  %rdi
        cmpq    $32,  %rdi
        jae     .Lloop32

        /* ---------------- tail: less than 32 elements left ---------------- */

.Lrest16:
        cmpq    $16, %rdi
        jb      .Lrest8
        vmovupd    0(%rsi), %ymm8
        vmovupd   32(%rsi), %ymm9
        vmovupd   64(%rsi), %ymm10
        vmovupd   96(%rsi), %ymm11
        vmulpd    %ymm8, %ymm8, %ymm8
        vmulpd    %ymm9, %ymm9, %ymm9
        vmulpd   %ymm10, %ymm10, %ymm10
        vmulpd   %ymm11, %ymm11, %ymm11
        vaddpd    %ymm8, %ymm0, %ymm0
        vaddpd    %ymm9, %ymm1, %ymm1
        vaddpd   %ymm10, %ymm2, %ymm2
        vaddpd   %ymm11, %ymm3, %ymm3
        addq    $128, %rsi
        subq    $16,  %rdi

.Lrest8:
        cmpq    $8, %rdi
        jb      .Lrest4
        vmovupd    0(%rsi), %ymm8
        vmovupd   32(%rsi), %ymm9
        vmulpd    %ymm8, %ymm8, %ymm8
        vmulpd    %ymm9, %ymm9, %ymm9
        vaddpd    %ymm8, %ymm0, %ymm0
        vaddpd    %ymm9, %ymm1, %ymm1
        addq    $64, %rsi
        subq    $8,  %rdi

.Lrest4:
        cmpq    $4, %rdi
        jb      .Lrest2
        vmovupd   0(%rsi), %xmm8                # 4 doubles; upper 128 bits -> 0
        vmulpd    %xmm8, %xmm8, %xmm8
        vaddpd    %ymm8, %ymm0, %ymm0           # upper lanes add 0.0
        addq    $32, %rsi
        subq    $4,  %rdi

.Lrest2:
        cmpq    $2, %rdi
        jb      .Lrest1
        vmovupd   0(%rsi), %xmm8                # 2 doubles (16 bytes valid)
        vmulpd    %xmm8, %xmm8, %xmm8
        vaddpd    %ymm8, %ymm0, %ymm0
        addq    $16, %rsi
        subq    $2,  %rdi

.Lrest1:
        testq   %rdi, %rdi
        jz      .Lreduce
        vmovsd    0(%rsi), %xmm8                # 1 double
        vmulsd    %xmm8, %xmm8, %xmm8           # lane0 = x^2, other lanes = 0
        vaddpd    %ymm8, %ymm0, %ymm0

        /* ----------------------- horizontal reduction --------------------- */

.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0             # 8 accumulators -> 4
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm7, %ymm6, %ymm6
        vaddpd  %ymm2, %ymm0, %ymm0             # -> 2
        vaddpd  %ymm6, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0             # -> 1 per lane (4 lanes)

        vextractf128 $1, %ymm0, %xmm1           # high 128 bits
        vaddpd  %xmm1, %xmm0, %xmm0             # [l0+l2, l1+l3]
        vpermilpd $1, %xmm0, %xmm1              # [l1+l3, l0+l2]
        vaddsd  %xmm1, %xmm0, %xmm0             # total sum in lane 0

        vsqrtsd %xmm0, %xmm0, %xmm0
        ret

.Lzero:
        vxorpd  %xmm0, %xmm0, %xmm0
        ret

        .size nrm2, .-nrm2

        .section .note.GNU-stack,"",@progbits
