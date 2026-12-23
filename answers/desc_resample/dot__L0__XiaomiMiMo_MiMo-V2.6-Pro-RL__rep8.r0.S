/*
 * double dot(long n, const double *x, const double *y);
 *
 * System V AMD64 ABI:  rdi = n, rsi = x, rdx = y, result in xmm0
 *
 * Strategy:
 *   - 256-bit (AVX) unaligned loads, 4 accumulators x 4 doubles per vector,
 *     main loop processes 16 elements (128 bytes) per iteration.
 *   - 4-wide vector epilogue, then a scalar epilogue (never reads past the
 *     end of the arrays).
 *   - Final pairwise reduction into xmm0.
 *   - Only plain vmulpd/vaddpd are used (no FMA), so every intermediate is
 *     rounded exactly like the C code does.
 */

        .text
        .p2align 4
        .globl  dot
        .type   dot, @function
dot:
        vpxorpd %ymm0,  %ymm0,  %ymm0          # acc0 = 0
        vpxorpd %ymm1,  %ymm1,  %ymm1          # acc1 = 0
        vpxorpd %ymm2,  %ymm2,  %ymm2          # acc2 = 0
        vpxorpd %ymm3,  %ymm3,  %ymm3          # acc3 = 0
        vpxorpd %ymm12, %ymm12, %ymm12         # scalar tail accumulator

        movq    %rdi, %rcx
        movq    %rdi, %r8
        shrq    $4, %rcx                        # rcx = n / 16
        andq    $15, %r8                        # r8  = n % 16
        testq   %rcx, %rcx
        je      .L_rest4

        .p2align 4
.L_loop16:                                      # 16 elements per iteration
        vmovupd 0(%rsi),   %ymm4
        vmovupd 32(%rsi),  %ymm5
        vmovupd 64(%rsi),  %ymm6
        vmovupd 96(%rsi),  %ymm7
        vmovupd 0(%rdx),   %ymm8
        vmovupd 32(%rdx),  %ymm9
        vmovupd 64(%rdx),  %ymm10
        vmovupd 96(%rdx),  %ymm11

        vmulpd  %ymm8,  %ymm4, %ymm8
        vaddpd  %ymm8,  %ymm0, %ymm0
        vmulpd  %ymm9,  %ymm5, %ymm9
        vaddpd  %ymm9,  %ymm1, %ymm1
        vmulpd  %ymm10, %ymm6, %ymm10
        vaddpd  %ymm10, %ymm2, %ymm2
        vmulpd  %ymm11, %ymm7, %ymm11
        vaddpd  %ymm11, %ymm3, %ymm3

        addq    $128, %rsi
        addq    $128, %rdx
        decq    %rcx
        jnz     .L_loop16

        .p2align 4
.L_rest4:                                       # 4 elements per iteration
        cmpq    $4, %r8
        jb      .L_rest1
        vmovupd (%rsi), %ymm4
        vmovupd (%rdx), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %r8
        jmp     .L_rest4

        .p2align 4
.L_rest1:                                       # 0..3 remaining elements
        testq   %r8, %r8
        je      .L_reduce
.L_scalar:
        vmovsd  (%rsi), %xmm4
        vmovsd  (%rdx), %xmm5
        vmulsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm12, %xmm12
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %r8
        jnz     .L_scalar

.L_reduce:                                      # horizontal reduction
        vaddpd      %ymm1, %ymm0, %ymm0
        vaddpd      %ymm3, %ymm2, %ymm2
        vaddpd      %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd      %xmm1, %xmm0, %xmm0         # [s0, s1, ..]
        vpermilpd   $1, %xmm0, %xmm1            # [s1, s0, ..]
        vaddsd      %xmm1, %xmm0, %xmm0         # s0 + s1
        vaddsd      %xmm12, %xmm0, %xmm0        # + tail sum
        vzeroupper
        ret
        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
