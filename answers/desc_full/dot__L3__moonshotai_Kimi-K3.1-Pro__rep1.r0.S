        .text
        .globl  dot
        .type   dot, @function
dot:
        # rdi = n, rsi = x, rdx = y
        # xmm0 = return value

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        cmpq    $16, %rdi
        jb      .Ltail_vectors

        .p2align 4
.Lloop_16:
        vmovupd   0(%rsi), %ymm4
        vmulpd    0(%rdx), %ymm4, %ymm4
        vaddpd    %ymm4, %ymm0, %ymm0

        vmovupd  32(%rsi), %ymm4
        vmulpd   32(%rdx), %ymm4, %ymm4
        vaddpd    %ymm4, %ymm1, %ymm1

        vmovupd  64(%rsi), %ymm4
        vmulpd   64(%rdx), %ymm4, %ymm4
        vaddpd    %ymm4, %ymm2, %ymm2

        vmovupd  96(%rsi), %ymm4
        vmulpd   96(%rdx), %ymm4, %ymm4
        vaddpd    %ymm4, %ymm3, %ymm3

        addq    $128, %rsi
        addq    $128, %rdx
        subq    $16, %rdi
        cmpq    $16, %rdi
        jae     .Lloop_16

.Ltail_vectors:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        cmpq    $4, %rdi
        jb      .Lhorizontal_sum

        .p2align 4
.Lloop_4:
        vmovupd (%rsi), %ymm4
        vmulpd  (%rdx), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rdi
        cmpq    $4, %rdi
        jae     .Lloop_4

.Lhorizontal_sum:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vpermilpd $1, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        testq   %rdi, %rdi
        jz      .Ldone

        .p2align 4
.Lscalar_loop:
        vmovsd  (%rsi), %xmm1
        vmulsd  (%rdx), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jnz     .Lscalar_loop

.Ldone:
        vzeroupper
        ret

        .size   dot, .-dot
        .section .note.GNU-stack,"",@progbits
