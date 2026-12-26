    .text
    .globl dot
    .type dot, @function
    .p2align 4
dot:
    # Four independent accumulators reduce addition-latency bottlenecks.
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    movq    %rdi, %rcx              # Remaining element count.
    cmpq    $16, %rcx
    jb      .Lremainder

    movq    %rcx, %rax
    shrq    $4, %rax                # Number of 16-element blocks.

    .p2align 4
.Lloop16:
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
    decq    %rax
    jnz     .Lloop16

.Lremainder:
    andq    $15, %rcx
    cmpq    $4, %rcx
    jb      .Lreduce

    .p2align 4
.Lloop4:
    vmovupd (%rsi), %ymm4
    vmulpd  (%rdx), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rcx
    cmpq    $4, %rcx
    jae     .Lloop4

.Lreduce:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    # Reduce four double-precision lanes to the low lane of xmm0.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # At most three scalar elements remain.
    testq   %rcx, %rcx
    jz      .Ldone

.Lscalar_loop:
    vmovsd  (%rsi), %xmm4
    vmulsd  (%rdx), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size dot, .-dot
    .section .note.GNU-stack,"",@progbits
