    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

.macro COMP off, dest
    movsd   \off(%rsi), \dest
    mulsd   %xmm9, \dest
    mulsd   %xmm2, \dest
    movsd   \off(%rdx), %xmm13
    mulsd   %xmm10, %xmm13
    mulsd   %xmm3, %xmm13
    addsd   %xmm13, \dest
    movsd   40+\off(%rcx), %xmm14
    subsd   \off(%rcx), %xmm14
    mulsd   %xmm7, %xmm14
    subsd   %xmm14, \dest
.endm

spark_rkupdate:
    divsd   %xmm1, %xmm0
    mulsd   %xmm0, %xmm4
    movapd  %xmm4, %xmm7            # k = c3*(dt/dx)
    movq    $0x3fe0000000000000, %rax
    movq    %rax, %xmm8             # 0.5
    testq   %rdi, %rdi
    jle     2f
1:
    movsd   (%rsi), %xmm9
    movsd   (%rdx), %xmm10
    # mass
    movapd  %xmm9, %xmm15
    mulsd   %xmm2, %xmm15
    movapd  %xmm10, %xmm13
    mulsd   %xmm3, %xmm13
    addsd   %xmm13, %xmm15
    movsd   40(%rcx), %xmm14
    subsd   (%rcx), %xmm14
    mulsd   %xmm7, %xmm14
    subsd   %xmm14, %xmm15
    COMP 8, %xmm0
    COMP 16, %xmm1
    COMP 24, %xmm4
    COMP 32, %xmm11
    maxsd   %xmm5, %xmm15
    divsd   %xmm15, %xmm0
    divsd   %xmm15, %xmm1
    divsd   %xmm15, %xmm4
    divsd   %xmm15, %xmm11
    maxsd   %xmm6, %xmm11
    movapd  %xmm0, %xmm12
    mulsd   %xmm0, %xmm12
    movapd  %xmm1, %xmm13
    mulsd   %xmm1, %xmm13
    addsd   %xmm13, %xmm12
    movapd  %xmm4, %xmm13
    mulsd   %xmm4, %xmm13
    addsd   %xmm13, %xmm12
    mulsd   %xmm8, %xmm12
    movapd  %xmm11, %xmm13
    subsd   %xmm12, %xmm13
    maxsd   %xmm6, %xmm13
    movsd   %xmm15, (%rdx)
    movsd   %xmm0, 8(%rdx)
    movsd   %xmm1, 16(%rdx)
    movsd   %xmm4, 24(%rdx)
    movsd   %xmm11, 32(%rdx)
    movsd   %xmm13, 40(%rdx)
    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jnz     1b
2:
    ret
    .size spark_rkupdate, .-spark_rkupdate
    .section .note.GNU-stack,"",@progbits
