    .text
    .globl scal
    .type scal, @function
scal:
    movq    %rdi, %rcx
    unpcklpd %xmm0, %xmm0        # broadcast a into both lanes
    shrq    $2, %rcx             # number of 4-element blocks
    jz      2f
1:
    movupd  (%rsi), %xmm1
    movupd  16(%rsi), %xmm2
    mulpd   %xmm0, %xmm1
    mulpd   %xmm0, %xmm2
    movupd  %xmm1, (%rsi)
    movupd  %xmm2, 16(%rsi)
    addq    $32, %rsi
    decq    %rcx
    jnz     1b
2:
    andq    $3, %rdi             # remaining 0..3 elements
    jz      4f
3:
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi)
    addq    $8, %rsi
    decq    %rdi
    jnz     3b
4:
    ret
    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
