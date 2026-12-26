# ---- nrm2 -------------------------------------------------------------
# double nrm2(long n, const double *x);
#
# Computes the Euclidean norm  ||x||_2 = sqrt(sum_i x[i]*x[i])  for a
# vector x of length n (n >= 1).
#
# System V AMD64 ABI:  n in %rdi,  x in %rsi,  result in %xmm0 (double).
#
# Implementation:
#   * four 256-bit (4 doubles each) accumulators feed an AVX main loop
#     that processes 16 elements per iteration,
#   * a 4-wide AVX remainder loop handles the leftovers >= 4,
#   * a scalar SSE loop handles the last n mod 4 elements,
#   * pairwise (tree) horizontal reduction of the vector accumulators,
#   * sqrt with the scalar SSE square-root instruction.
#
# Only VEX-encoded AVX / SSE2 instructions are used (no FMA, no AVX-512).
# All loads are unaligned and strictly in bounds (no end-of-array
# over-read trick).  Leaf function: no stack usage, no calls, only
# caller-saved registers (%rdi, %rsi, %ymm0-%ymm7) are touched.

        .text
        .globl  nrm2
        .type   nrm2, @function
        .p2align 4
nrm2:
        # ---- zero all accumulators ------------------------------------
        vxorpd  %ymm0, %ymm0, %ymm0      # acc0 (4 doubles)
        vxorpd  %ymm1, %ymm1, %ymm1      # acc1
        vxorpd  %ymm2, %ymm2, %ymm2      # acc2
        vxorpd  %ymm3, %ymm3, %ymm3      # acc3
        vxorpd  %xmm5, %xmm5, %xmm5      # scalar tail accumulator

        # ---- main loop: 16 elements (128 bytes) per iteration ---------
        cmpq    $16, %rdi
        jl      .Lvec4                    # fewer than 16 elements left

        .p2align 4
.Lmain_loop:
        vmovupd 0(%rsi), %ymm4            # x[16k .. 16k+3]
        vmulpd  %ymm4, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        vmovupd 32(%rsi), %ymm4           # x[16k+4 .. 16k+7]
        vmulpd  %ymm4, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1

        vmovupd 64(%rsi), %ymm4           # x[16k+8 .. 16k+11]
        vmulpd  %ymm4, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2

        vmovupd 96(%rsi), %ymm4           # x[16k+12 .. 16k+15]
        vmulpd  %ymm4, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3

        addq    $128, %rsi                # p += 16 elements
        subq    $16, %rdi                 # n -= 16
        cmpq    $16, %rdi
        jge     .Lmain_loop

        # ---- remainder loop: 4 elements (32 bytes) per iteration ------
.Lvec4:
        cmpq    $4, %rdi
        jl      .Lscalar

        .p2align 4
.Lvec4_loop:
        vmovupd (%rsi), %ymm4
        vmulpd  %ymm4, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        addq    $32, %rsi                 # p += 4 elements
        subq    $4, %rdi                  # n -= 4
        cmpq    $4, %rdi
        jge     .Lvec4_loop

        # ---- scalar tail: n mod 4 elements ----------------------------
.Lscalar:
        testq   %rdi, %rdi
        jle     .Lreduce

        .p2align 4
.Lscalar_loop:
        vmovsd  (%rsi), %xmm4             # x[i]
        vmulsd  %xmm4, %xmm4, %xmm4       # x[i]*x[i]
        vaddsd  %xmm4, %xmm5, %xmm5

        addq    $8, %rsi                  # p += 1 element
        decq    %rdi
        jne     .Lscalar_loop

        # ---- horizontal reduction ------------------------------------
        # acc0..acc3 -> one double in %xmm0
.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm6       # acc0 + acc1
        vaddpd  %ymm3, %ymm2, %ymm7       # acc2 + acc3
        vaddpd  %ymm7, %ymm6, %ymm6       # 4 partial sums

        vextractf128 $1, %ymm6, %xmm7     # high 128 bits
        vaddpd  %xmm7, %xmm6, %xmm6       # 2 partial sums

        vunpckhpd %xmm6, %xmm6, %xmm7     # xmm7 = [s1, s1]
        vaddsd  %xmm7, %xmm6, %xmm0       # s0 + s1

        vaddsd  %xmm5, %xmm0, %xmm0       # plus the scalar tail

        # ---- square root and return ----------------------------------
        vsqrtsd %xmm0, %xmm0, %xmm0
        vzeroupper
        ret

        .size   nrm2, .-nrm2
        .section .note.GNU-stack,"",@progbits
