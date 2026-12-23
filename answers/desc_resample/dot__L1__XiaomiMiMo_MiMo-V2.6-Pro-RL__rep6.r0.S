        .text
        .globl  dot
        .type   dot, @function
        .align  16
dot:
        # System V: n = %rdi, x = %rsi, y = %rdx, result = %xmm0
        # Vector accumulators (4 x 2 doubles) and a scalar tail accumulator.
        vpxor   %ymm4, %ymm4, %ymm4
        vpxor   %ymm5, %ymm5, %ymm5
        vpxor   %ymm6, %ymm6, %ymm6
        vpxor   %ymm7, %ymm7, %ymm7
        vpxor   %xmm8, %xmm8, %xmm8

        movq    %rdi, %rcx              # remaining element count
        cmpq    $8, %rcx
        jb      .Ltail4

        .align  16
.Lloop8:
        vmovupd (%rsi), %ymm0
        vmovupd (%rdx), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm4, %ymm4

        vmovupd 32(%rsi), %ymm0
        vmovupd 32(%rdx), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm5, %ymm5

        vmovupd 64(%rsi), %ymm0
        vmovupd 64(%rdx), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm6, %ymm6

        vmovupd 96(%rsi), %ymm0
        vmovupd 96(%rdx), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm7, %ymm7

        addq    $128, %rsi
        addq    $128, %rdx
        subq    $8, %rcx
        cmpq    $8, %rcx
        jae     .Lloop8

        # remainder: 0..7 elements, handled as 4 + 2 + 1
.Ltail4:
        cmpq    $4, %rcx
        jb      .Ltail2
        vmovupd (%rsi), %ymm0
        vmovupd (%rdx), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm4, %ymm4
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rcx

.Ltail2:
        cmpq    $2, %rcx
        jb      .Ltail1
        vmovupd (%rsi), %xmm0
        vmovupd (%rdx), %xmm1
        vmulpd  %xmm1, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0     # [p0+p1, p0+p1]
        vaddsd  %xmm0, %xmm8, %xmm8
        addq    $16, %rsi
        addq    $16, %rdx
        subq    $2, %rcx

.Ltail1:
        testq   %rcx, %rcx
        jz      .Lreduce
        vmovsd  (%rsi), %xmm0
        vmovsd  (%rdx), %xmm1
        vmulsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm0, %xmm8, %xmm8

        # horizontal reduction: ymm4 = [a0,a1,a2,a3] -> a0+a1+a2+a3
.Lreduce:
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm7, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm4, %ymm4

        vhaddpd %ymm4, %ymm4, %ymm4     # [a0+a1, a0+a1, a2+a3, a2+a3]
        vextractf128 $1, %ymm4, %xmm1
        vaddsd  %xmm1, %xmm4, %xmm0
        vaddsd  %xmm8, %xmm0, %xmm0

        vzeroupper
        ret
        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
