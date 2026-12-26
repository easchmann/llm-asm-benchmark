        .text
        .globl  nrm2
        .type   nrm2, @function
        .p2align 4
nrm2:
        # rdi = n (>= 1), rsi = x
        #
        # sum of squares is accumulated in 4 independent YMM registers
        # (16 doubles per iteration) to shorten the dependency chains,
        # plus a scalar accumulator for the leftover elements.
        # No calls, no FMA (only AVX/AVX2 SSE2 instructions).
        #
        vpxor   %ymm0, %ymm0, %ymm0          # acc0
        vpxor   %ymm1, %ymm1, %ymm1          # acc1
        vpxor   %ymm2, %ymm2, %ymm2          # acc2
        vpxor   %ymm3, %ymm3, %ymm3          # acc3
        vpxor   %ymm8, %ymm8, %ymm8          # scalar accumulator

        movq    %rdi, %rcx
        shrq    $4, %rcx                      # nblocks = n / 16
        je      .Ltail

        .p2align 4
.Lloop16:
        vmovupd (%rsi), %ymm4                 # unaligned loads: any alignment
        vmovupd 32(%rsi), %ymm5
        vmovupd 64(%rsi), %ymm6
        vmovupd 96(%rsi), %ymm7
        addq    $128, %rsi

        vmulpd  %ymm4, %ymm4, %ymm4           # x*x
        vmulpd  %ymm5, %ymm5, %ymm5
        vmulpd  %ymm6, %ymm6, %ymm6
        vmulpd  %ymm7, %ymm7, %ymm7

        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3

        decq    %rcx
        jnz     .Lloop16

.Ltail:
        movq    %rdi, %rcx
        andq    $15, %rcx                     # remaining = n % 16 (== n if n < 16)
        je      .Lreduce

.Ltail4:                                      # 4 elements at a time
        cmpq    $4, %rcx
        jb      .Ltail1
        vmovupd (%rsi), %ymm4
        addq    $32, %rsi
        vmulpd  %ymm4, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        subq    $4, %rcx
        jmp     .Ltail4

.Ltail1:                                      # final 1..3 elements, scalar
        testq   %rcx, %rcx
        jz      .Lreduce
        vmovsd  (%rsi), %xmm5
        addq    $8, %rsi
        vmulsd  %xmm5, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm8, %xmm8
        decq    %rcx
        jmp     .Ltail1

.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        vextractf128 $1, %ymm0, %xmm1         # high half
        vaddpd  %xmm1, %xmm0, %xmm0           # 2 partial sums
        vaddsd  %xmm8, %xmm0, %xmm0           # fold in scalar leftovers
        vhaddpd %xmm0, %xmm0, %xmm0           # lane0 = total sum
        vsqrtsd %xmm0, %xmm0, %xmm0           # result in xmm0 (return value)

        vzeroupper
        ret

        .size   nrm2, .-nrm2

        .section .note.GNU-stack,"",@progbits
