    .text
    .p2align 4
    .globl dot
    .type dot, @function
dot:
    # Four independent accumulators hide floating-point addition latency.
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    movq    %rdi, %rcx
    shrq    $4, %rcx              # Number of 16-element blocks
    andq    $15, %rdi             # Elements remaining after those blocks
    testq   %rcx, %rcx
    jz      .Lreduce_accumulators

    .p2align 4
.Lloop16:
    vmovupd   (%rsi), %ymm4
    vmulpd    (%rdx), %ymm4, %ymm4
    vaddpd    %ymm4, %ymm0, %ymm0

    vmovupd   32(%rsi), %ymm4
    vmulpd    32(%rdx), %ymm4, %ymm4
    vaddpd    %ymm4, %ymm1, %ymm1

    vmovupd   64(%rsi), %ymm4
    vmulpd    64(%rdx), %ymm4, %ymm4
    vaddpd    %ymm4, %ymm2, %ymm2

    vmovupd   96(%rsi), %ymm4
    vmulpd    96(%rdx), %ymm4, %ymm4
    vaddpd    %ymm4, %ymm3, %ymm3

    addq    $128, %rsi
    addq    $128, %rdx
    decq    %rcx
    jnz     .Lloop16

.Lreduce_accumulators:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    # Process complete groups of four remaining elements.
    movq    %rdi, %rcx
    shrq    $2, %rcx
    andq    $3, %rdi              # Final scalar element count
    testq   %rcx, %rcx
    jz      .Lhorizontal_sum

    .p2align 4
.Lloop4:
    vmovupd (%rsi), %ymm4
    vmulpd  (%rdx), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lloop4

.Lhorizontal_sum:
    # Sum the four lanes of ymm0 into the low lane of xmm0.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    testq   %rdi, %rdi
    jz      .Ldone

    .p2align 4
.Lscalar_tail:
    vmovsd  (%rsi), %xmm1
    vmulsd  (%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar_tail

.Ldone:
    vzeroupper
    ret
    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
