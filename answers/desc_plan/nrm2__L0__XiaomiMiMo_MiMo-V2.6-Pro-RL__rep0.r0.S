# nrm2.S -- double nrm2(long n, const double *x)
#
# System V AMD64 ABI:
#   %rdi = n (element count, >= 1)
#   %rsi = x (pointer to n doubles, any alignment)
#   returns sqrt(sum_i x[i]*x[i]) in %xmm0
#
# AVX (256-bit) vectorized, 8 elements per main-loop iteration with two
# independent accumulators, 4-wide tail, then scalar tail (0..3 elements).
# No calls, no stack usage, no callee-saved registers touched.

        .text
        .globl  nrm2
        .type   nrm2, @function
nrm2:
        # zero accumulators:
        #   %ymm0  : 4-lane partial sum A
        #   %ymm1  : 4-lane partial sum B (later reused for the 4-wide tail)
        #   %xmm11 : scalar tail sum
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %xmm11, %xmm11, %xmm11

        cmp     $8, %rdi
        jb      .Ltail4                 # n < 8 -> skip the main loop

        .p2align 4
.Lloop8:
        vmovupd 0(%rsi), %ymm2          # x[i .. i+3]
        vmovupd 32(%rsi), %ymm3         # x[i+4 .. i+7]

        vmulpd  %ymm2, %ymm2, %ymm2     # x[j]^2
        vaddpd  %ymm2, %ymm0, %ymm0     # accumulate into A
        vmulpd  %ymm3, %ymm3, %ymm3     # x[j]^2
        vaddpd  %ymm3, %ymm1, %ymm1     # accumulate into B

        add     $64, %rsi               # advance pointer by 8 doubles
        sub     $8, %rdi                # 8 elements done
        cmp     $8, %rdi
        jae     .Lloop8

.Ltail4:
        cmp     $4, %rdi
        jb      .Lscalar                # fewer than 4 left
        vmovupd 0(%rsi), %ymm2          # 4 remaining-or-more: at most one block
        vmulpd  %ymm2, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1     # reuse accumulator B
        add     $32, %rsi
        sub     $4, %rdi

.Lscalar:
        test    %rdi, %rdi
        jz      .Lreduce
.Lloop1:
        vmovsd  0(%rsi), %xmm10
        vmulsd  %xmm10, %xmm10, %xmm10
        vaddsd  %xmm10, %xmm11, %xmm11
        add     $8, %rsi
        dec     %rdi
        jnz     .Lloop1

.Lreduce:
        # horizontal reduction of the 8 vector lanes + scalar tail
        vaddpd      %ymm1, %ymm0, %ymm0        # pairwise A+B
        vextractf128 $1, %ymm0, %xmm1           # upper 2 lanes
        vaddpd      %xmm1, %xmm0, %xmm0         # 2-lane sums
        vunpckhpd   %xmm0, %xmm0, %xmm1         # hi lane -> both lanes
        vaddsd      %xmm1, %xmm0, %xmm0         # full scalar sum (vector part)
        vaddsd      %xmm11, %xmm0, %xmm0        # + scalar tail part

        vsqrtsd     %xmm0, %xmm0, %xmm0         # sqrt(s)
        vzeroupper                              # avoid AVX->legacy transition cost
        ret

        .size   nrm2, .-nrm2

        .section .note.GNU-stack,"",@progbits
