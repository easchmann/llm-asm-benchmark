    .text
    .globl dot
    .type dot, @function
    .p2align 4
dot:
    # Arguments:
    #   rdi = n
    #   rsi = x
    #   rdx = y
    # Four independent accumulators reduce the addition dependency chain.
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    cmpq    $16, %rdi
    jb      .Lcombine_accumulators

    .p2align 4
.Lloop16:
    vmovupd   0(%rsi), %ymm4
    vmovupd   0(%rdx), %ymm5
    vmulpd    %ymm5, %ymm4, %ymm4
    vaddpd    %ymm4, %ymm0, %ymm0

    vmovupd  32(%rsi), %ymm4
    vmovupd  32(%rdx), %ymm5
    vmulpd    %ymm5, %ymm4, %ymm4
    vaddpd    %ymm4, %ymm1, %ymm1

    vmovupd  64(%rsi), %ymm4
    vmovupd  64(%rdx), %ymm5
    vmulpd    %ymm5, %ymm4, %ymm4
    vaddpd    %ymm4, %ymm2, %ymm2

    vmovupd  96(%rsi), %ymm4
    vmovupd  96(%rdx), %ymm5
    vmulpd    %ymm5, %ymm4, %ymm4
    vaddpd    %ymm4, %ymm3, %ymm3

    addq    $128, %rsi
    addq    $128, %rdx
    subq    $16, %rdi
    cmpq    $16, %rdi
    jae     .Lloop16

.Lcombine_accumulators:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    cmpq    $4, %rdi
    jb      .Lhorizontal_sum

    .p2align 4
.Lloop4:
    vmovupd (%rsi), %ymm4
    vmovupd (%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    cmpq    $4, %rdi
    jae     .Lloop4

.Lhorizontal_sum:
    # Reduce four 64-bit lanes to the low lane of xmm0.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd       %xmm1, %xmm0, %xmm0
    vunpckhpd    %xmm0, %xmm0, %xmm1
    vaddsd       %xmm1, %xmm0, %xmm0

    testq   %rdi, %rdi
    jz      .Ldone

    .p2align 4
.Ltail:
    vmovsd  (%rsi), %xmm1
    vmulsd  (%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Ltail

.Ldone:
    vzeroupper
    ret
    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
