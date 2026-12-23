# dot.s
#   double dot(long n, const double *x, const double *y)
#
# System V AMD64 ABI:  rdi = n, rsi = x, rdx = y, result in xmm0.
# Vectorized with AVX (256-bit) using SSE2/AVX only; no calls.

        .text
        .globl  dot
        .type   dot, @function
        .align  16
dot:
        # six independent accumulators kept in ymm0..ymm3 (and temps ymm4..7)
        vxorpd  ymm0, ymm0, ymm0            # acc0
        vxorpd  ymm1, ymm1, ymm1            # acc1
        vxorpd  ymm2, ymm2, ymm2            # acc2
        vxorpd  ymm3, ymm3, ymm3            # acc3

        mov     r8, rdi
        shr     r8, 4                       # r8 = n / 16  (16-element chunks)
        je      .Llt16

        .p2align 4
.L16:
        vmovupd ymm4, [rsi]
        vmovupd ymm5, [rsi + 32]
        vmovupd ymm6, [rsi + 64]
        vmovupd ymm7, [rsi + 96]

        vmulpd  ymm4, ymm4, [rdx]
        vmulpd  ymm5, ymm5, [rdx + 32]
        vmulpd  ymm6, ymm6, [rdx + 64]
        vmulpd  ymm7, ymm7, [rdx + 96]

        vaddpd  ymm0, ymm0, ymm4
        vaddpd  ymm1, ymm1, ymm5
        vaddpd  ymm2, ymm2, ymm6
        vaddpd  ymm3, ymm3, ymm7

        add     rsi, 128
        add     rdx, 128
        dec     r8
        jnz     .L16

.Llt16:
        mov     r8, rdi
        and     r8, 15                      # r8 = leftover count, 0..15
        mov     r9, r8
        shr     r9, 2                       # r9 = leftover 4-element blocks
        je      .Ltail

        .p2align 4
.L4:
        vmovupd ymm4, [rsi]
        vmulpd  ymm4, ymm4, [rdx]
        vaddpd  ymm0, ymm0, ymm4
        add     rsi, 32
        add     rdx, 32
        dec     r9
        jnz     .L4

.Ltail:
        and     r8, 3                       # r8 = 0..3 remaining elements
        jz      .Lreduce

        vxorpd  xmm8, xmm8, xmm8            # tail accumulator (upper lanes zeroed)
        cmp     r8, 2
        jb      .Lscalar                    # only one element left

        vmovupd xmm9, [rsi]                 # two elements at once
        vmulpd  xmm9, xmm9, [rdx]
        vaddpd  xmm8, xmm8, xmm9
        add     rsi, 16
        add     rdx, 16
        sub     r8, 2

.Lscalar:
        test    r8, r8
        jz      .Lcombine
        vmovsd  xmm9, [rsi]                 # last single element
        vmulsd  xmm9, xmm9, [rdx]
        vaddsd  xmm8, xmm8, xmm9

.Lcombine:
        vaddpd  ymm0, ymm0, ymm8            # fold tail into lane 0/1
.Lreduce:
        # horizontal reduction of ymm0..ymm3
        vaddpd  ymm0, ymm0, ymm1
        vaddpd  ymm2, ymm2, ymm3
        vaddpd  ymm0, ymm0, ymm2
        vextractf128 xmm1, ymm0, 1
        vaddpd  xmm0, xmm0, xmm1            # [s0+s2, s1+s3]
        vpermilpd xmm1, xmm0, 1             # [s1+s3, s0+s2]
        vaddsd  xmm0, xmm0, xmm1            # total in xmm0[63:0]

        vzeroupper
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
