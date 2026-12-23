    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    pushq   %r12
    movq    %rdi, %r12
    xorq    %rcx, %rcx
    movdqa  .Lmask(%rip), %xmm3

    # Phase 1: find amax = max|x[i]|
    xorpd   %xmm2, %xmm2
    shrq    $1, %rdi
1:  movupd  (%rsi, %rcx, 8), %xmm0
    andpd   %xmm3, %xmm0
    maxpd   %xmm2, %xmm0
    movapd  %xmm0, %xmm2
    addq    $2, %rcx
    decq    %rdi
    jg      1b
    testq   $1, %r12
    jz      2f
    xorpd   %xmm0, %xmm0
    movlpd  (%rsi, %rcx, 8), %xmm0
    andpd   %xmm3, %xmm0
    maxpd   %xmm2, %xmm0
    movapd  %xmm0, %xmm2
2:  # Combine lanes: get max of both lanes into low lane
    shufpd  $3, %xmm2, %xmm0
    maxsd   %xmm2, %xmm0
    # If amax == 0, return 0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je      .Lzero
    # inv_amax = 1/amax
    movsd   %xmm0, %xmm1
    movsd   .Lone(%rip), %xmm0
    divsd   %xmm1, %xmm0
    # Broadcast inv_amax (low lane) to both lanes of xmm2
    shufpd  $0, %xmm0, %xmm2

    # Phase 2: sum of (x[i]/amax)^2
    xorpd   %xmm4, %xmm4
    xorq    %rcx, %rcx
    movq    %r12, %rdi
    shrq    $1, %rdi
3:  movupd  (%rsi, %rcx, 8), %xmm0
    mulpd   %xmm2, %xmm0
    mulpd   %xmm0, %xmm0
    addpd   %xmm4, %xmm0
    movapd  %xmm0, %xmm4
    addq    $2, %rcx
    decq    %rdi
    jg      3b
    testq   $1, %r12
    jz      4f
    xorpd   %xmm0, %xmm0
    movlpd  (%rsi, %rcx, 8), %xmm0
    mulsd   %xmm2, %xmm0
    mulsd   %xmm0, %xmm0
    addsd   %xmm4, %xmm0
    movapd  %xmm0, %xmm4
4:  # result = amax * sqrt(sum)
    haddpd  %xmm4, %xmm4
    sqrtsd  %xmm4, %xmm4
    mulsd   %xmm1, %xmm4
    movapd  %xmm4, %xmm0
    popq    %r12
    ret

.Lzero:
    xorpd   %xmm0, %xmm0
    popq    %r12
    ret

    .p2align 4
.Lmask:
    .quad   0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
.Lone:
    .double 1.0
    .size nrm2, .-nrm2
