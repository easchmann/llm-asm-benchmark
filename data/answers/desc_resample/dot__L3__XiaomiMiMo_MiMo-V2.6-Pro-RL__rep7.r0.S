# double dot(long n, const double *x, const double *y)
#
# System V AMD64 ABI:  rdi = n, rsi = x, rdx = y, result in xmm0
#
# Strategy:
#   * main loop: 32 doubles per iteration (8 independent 256-bit accumulators)
#   * vector tail: 4 doubles per iteration into accumulator ymm0
#   * scalar tail: 1 double per iteration into xmm8
#   * finally reduce the accumulators into a single double

        .text
        .globl  dot
        .type   dot, @function
        .p2align 4
dot:
        # ---- zero the eight vector accumulators -------------------------
        vxorpd  %ymm0,  %ymm0,  %ymm0      # acc for x[0..0]  offset   0
        vxorpd  %ymm1,  %ymm1,  %ymm1      # offset  32 bytes
        vxorpd  %ymm2,  %ymm2,  %ymm2      # offset  64 bytes
        vxorpd  %ymm3,  %ymm3,  %ymm3      # offset  96 bytes
        vxorpd  %ymm4,  %ymm4,  %ymm4      # offset 128 bytes
        vxorpd  %ymm5,  %ymm5,  %ymm5      # offset 160 bytes
        vxorpd  %ymm6,  %ymm6,  %ymm6      # offset 192 bytes
        vxorpd  %ymm7,  %ymm7,  %ymm7      # offset 224 bytes

        vxorpd  %xmm8,  %xmm8,  %xmm8      # scalar accumulator

        movq    %rdi, %r8                   # r8 = remaining elements

        # ---- main loop: 32 elements per iteration ----------------------
        cmpq    $32, %r8
        jb      .L_rest
        .p2align 4
.L_loop32:
        vmovupd (%rsi),        %ymm8
        vmovupd 32(%rsi),      %ymm9
        vmovupd 64(%rsi),      %ymm10
        vmovupd 96(%rsi),      %ymm11
        vmovupd 128(%rsi),     %ymm12
        vmovupd 160(%rsi),     %ymm13
        vmovupd 192(%rsi),     %ymm14
        vmovupd 224(%rsi),     %ymm15

        vmulpd  (%rdx),        %ymm8,  %ymm8
        vmulpd  32(%rdx),      %ymm9,  %ymm9
        vmulpd  64(%rdx),      %ymm10, %ymm10
        vmulpd  96(%rdx),      %ymm11, %ymm11
        vmulpd  128(%rdx),     %ymm12, %ymm12
        vmulpd  160(%rdx),     %ymm13, %ymm13
        vmulpd  192(%rdx),     %ymm14, %ymm14
        vmulpd  224(%rdx),     %ymm15, %ymm15

        vaddpd  %ymm8,  %ymm0, %ymm0
        vaddpd  %ymm9,  %ymm1, %ymm1
        vaddpd  %ymm10, %ymm2, %ymm2
        vaddpd  %ymm11, %ymm3, %ymm3
        vaddpd  %ymm12, %ymm4, %ymm4
        vaddpd  %ymm13, %ymm5, %ymm5
        vaddpd  %ymm14, %ymm6, %ymm6
        vaddpd  %ymm15, %ymm7, %ymm7

        addq    $256, %rsi
        addq    $256, %rdx
        subq    $32,  %r8
        cmpq    $32,  %r8
        jae     .L_loop32

        # ---- vector tail: 4 elements per iteration ---------------------
.L_rest:
        cmpq    $4, %r8
        jb      .L_scalar
        .p2align 4
.L_loop4:
        vmovupd (%rsi), %ymm8
        vmulpd  (%rdx), %ymm8, %ymm8
        vaddpd  %ymm8,  %ymm0, %ymm0

        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4,  %r8
        cmpq    $4,  %r8
        jae     .L_loop4

        # ---- scalar tail: remaining 1..3 elements ----------------------
.L_scalar:
        testq   %r8, %r8
        jz      .L_reduce
.L_loop1:
        vmovsd  (%rsi), %xmm9
        vmulsd  (%rdx), %xmm9, %xmm9
        vaddsd  %xmm9,  %xmm8, %xmm8

        addq    $8, %rsi
        addq    $8, %rdx
        decq    %r8
        jnz     .L_loop1

        # ---- horizontal reduction --------------------------------------
.L_reduce:
        vaddpd  %ymm1,  %ymm0, %ymm0        # fold the eight accumulators
        vaddpd  %ymm3,  %ymm2, %ymm2
        vaddpd  %ymm5,  %ymm4, %ymm4
        vaddpd  %ymm7,  %ymm6, %ymm6
        vaddpd  %ymm2,  %ymm0, %ymm0
        vaddpd  %ymm6,  %ymm4, %ymm4
        vaddpd  %ymm4,  %ymm0, %ymm0

        vextractf128 $1, %ymm0, %xmm1       # xmm1 = high half
        vaddpd  %xmm1, %xmm0, %xmm0         # 4 -> 2 doubles
        vpermilpd $1, %xmm0, %xmm1          # swap the two lanes
        vaddsd  %xmm1, %xmm0, %xmm0         # 2 -> 1 double (in xmm0[0])
        vaddsd  %xmm8, %xmm0, %xmm0         # add single-element tail

        vzeroupper
        ret
        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
