    .text
    .globl dot
    .type dot, @function
    .p2align 4
dot:
    # Four independent accumulators, processing 16 doubles per iteration.
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    movq    %rdi, %rax
    andq    $15, %rdi              # remaining element count
    shrq    $4, %rax               # number of 16-element blocks
    jz      .Lbulk_done

    .p2align 4
.Lbulk_loop:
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
    jnz     .Lbulk_loop

.Lbulk_done:
    # Process complete four-element vectors left in the remainder.
    cmpq    $4, %rdi
    jb      .Lreduce

.Lvector_tail:
    vmovupd (%rsi), %ymm4
    vmulpd  (%rdx), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    cmpq    $4, %rdi
    jae     .Lvector_tail

.Lreduce:
    # Combine the accumulators, then horizontally reduce four doubles.
    vaddpd        %ymm1, %ymm0, %ymm0
    vaddpd        %ymm3, %ymm2, %ymm2
    vaddpd        %ymm2, %ymm0, %ymm0
    vextractf128  $1, %ymm0, %xmm1
    vaddpd        %xmm1, %xmm0, %xmm0
    vpermilpd     $1, %xmm0, %xmm1
    vaddsd        %xmm1, %xmm0, %xmm0

    # At most three scalar elements remain.
    testq   %rdi, %rdi
    jz      .Ldone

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
