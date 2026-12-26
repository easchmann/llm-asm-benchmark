    .file   "dot.s"
    .text
    .globl  dot
    .type   dot, @function
    .code64

dot:
    movq    %rdi, %rax
    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %ymm1, %ymm1, %ymm1
    vxorpd  %xmm2, %xmm2, %xmm2

    cmpq    $8, %rax
    jb      .Lremainder

.Lmain_loop:
    vmulpd  (%rsi), (%rdx), %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    vmulpd  32(%rsi), 32(%rdx), %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $64, %rsi
    addq    $64, %rdx
    subq    $8, %rax
    cmpq    $8, %rax
    jae     .Lmain_loop

.Lremainder:
    testq   %rax, %rax
    je      .Lcombine
    cmpq    $2, %rax
    jb      .Lsingle

.Lrem_pairs:
    vmulpd  (%rsi), (%rdx), %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    addq    $16, %rsi
    addq    $16, %rdx
    subq    $2, %rax
    cmpq    $2, %rax
    jae     .Lrem_pairs
    testq   %rax, %rax
    je      .Lcombine

.Lsingle:
    vmulsd  (%rsi), (%rdx), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

.Lcombine:
    # Horizontal sum of ymm0
    vextractf128 $0, %ymm0, %xmm4
    vextractf128 $1, %ymm0, %xmm5
    vaddpd    %xmm5, %xmm4, %xmm4

    # Horizontal sum of ymm1
    vextractf128 $0, %ymm1, %xmm5
    vextractf128 $1, %ymm1, %xmm6
    vaddpd    %xmm6, %xmm5, %xmm5

    # Sum all partials
    vaddpd    %xmm5, %xmm4, %xmm4
    vaddpd    %xmm2, %xmm4, %xmm4

    # Final scalar reduction: xmm4 = [a, b], compute a+b
    movhpd    %xmm4, %xmm5
    vaddsd    %xmm5, %xmm4, %xmm0

    ret
