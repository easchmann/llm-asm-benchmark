    .globl dot
    .text
    .p2align 4

dot:
    # Arguments: rdi = n, rsi = x, rdx = y
    # Return: xmm0 = dot product

    # Zero 256-bit accumulators
    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %ymm1, %ymm1, %ymm1
    vpxor   %ymm2, %ymm2, %ymm2
    vpxor   %ymm3, %ymm3, %ymm3

    # r9 = n & ~15 (number of elements in main loop, multiple of 16)
    movq    %rdi, %r9
    andq    $-16, %r9

    # rcx = main loop counter
    movq    %r9, %rcx

.Lmain_loop:
    vmovupd (%rsi), %ymm4
    vmulpd  (%rdx), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd 8(%rsi), %ymm4
    vmulpd  8(%rdx), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    vmovupd 16(%rsi), %ymm4
    vmulpd  16(%rdx), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    vmovupd 24(%rsi), %ymm4
    vmulpd  24(%rdx), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    addq    $64, %rsi
    addq    $64, %rdx
    subq    $16, %rcx
    jg      .Lmain_loop

    # Reduce 4 YMM accumulators into one XMM
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    movhlps %xmm0, %xmm4
    addpd   %xmm4, %xmm0

    # Scalar remainder: n - (n & ~15) = n % 16 elements
    subq    %r9, %rdi

.Lremainder:
    cmpq    $0, %rdi
    jle     .Ldone
    movsd   (%rsi), %xmm5
    mulsd   (%rdx), %xmm5
    addsd   %xmm5, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jmp     .Lremainder

.Ldone:
    ret
