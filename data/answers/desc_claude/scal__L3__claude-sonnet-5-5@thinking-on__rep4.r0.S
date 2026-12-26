    .text
    .globl scal
    .type scal, @function
scal:
    movq    %rdi, %rcx
    unpcklpd %xmm0, %xmm0        # broadcast a to both lanes
    cmpq    $8, %rcx
    jb      2f
1:
    movupd  (%rsi), %xmm1
    movupd  16(%rsi), %xmm2
    movupd  32(%rsi), %xmm3
    movupd  48(%rsi), %xmm4
    mulpd   %xmm0, %xmm1
    mulpd   %xmm0, %xmm2
    mulpd   %xmm0, %xmm3
    mulpd   %xmm0, %xmm4
    movupd  %xmm1, (%rsi)
    movupd  %xmm2, 16(%rsi)
    movupd  %xmm3, 32(%rsi)
    movupd  %xmm4, 48(%rsi)
    addq    $64, %rsi
    subq    $8, %rcx
    cmpq    $8, %rcx
    jae     1b
2:
    cmpq    $2, %rcx
    jb      3f
    movupd  (%rsi), %xmm1
    mulpd   %xmm0, %xmm1
    movupd  %xmm1, (%rsi)
    addq    $16, %rsi
    subq    $2, %rcx
    jmp     2b
3:
    testq   %rcx, %rcx
    jz      4f
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi)
4:
    ret
    .size scal, .-scal
    .section .note.GNU-stack,"",@progbits
