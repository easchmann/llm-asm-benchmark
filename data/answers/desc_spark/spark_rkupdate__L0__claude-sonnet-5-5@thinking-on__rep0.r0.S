    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

.macro COMP v, dst
    .if \v == 0
    movsd   0(%rsi), \dst
    .else
    movsd   8*\v(%rsi), \dst
    mulsd   %xmm8, \dst
    .endif
    mulsd   %xmm2, \dst
    movsd   8*\v(%rdx), %xmm15
    .if \v != 0
    mulsd   %xmm9, %xmm15
    .endif
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, \dst
    movsd   40+8*\v(%rcx), %xmm15
    subsd   8*\v(%rcx), %xmm15
    mulsd   %xmm0, %xmm15
    mulsd   %xmm4, %xmm15
    subsd   %xmm15, \dst
.endm

spark_rkupdate:
    divsd   %xmm1, %xmm0            # r = dt/dx
    movabsq $0x3FE0000000000000, %rax
    movq    %rax, %xmm7             # 0.5
1:
    movsd   0(%rsi), %xmm8          # a[DENS]
    movsd   0(%rdx), %xmm9          # b[DENS]
    COMP 0, %xmm10
    COMP 1, %xmm11
    COMP 2, %xmm12
    COMP 3, %xmm13
    COMP 4, %xmm14
    maxsd   %xmm5, %xmm10           # rho = u0 > smalldens ? u0 : smalldens
    divsd   %xmm10, %xmm11
    divsd   %xmm10, %xmm12
    divsd   %xmm10, %xmm13
    divsd   %xmm10, %xmm14
    movapd  %xmm6, %xmm8
    maxsd   %xmm14, %xmm8           # e = smalle > e ? smalle : e
    movapd  %xmm11, %xmm9
    mulsd   %xmm11, %xmm9
    movapd  %xmm12, %xmm15
    mulsd   %xmm12, %xmm15
    addsd   %xmm15, %xmm9
    movapd  %xmm13, %xmm15
    mulsd   %xmm13, %xmm15
    addsd   %xmm15, %xmm9
    mulsd   %xmm7, %xmm9
    movapd  %xmm8, %xmm14
    subsd   %xmm9, %xmm14           # ei
    movapd  %xmm6, %xmm15
    maxsd   %xmm14, %xmm15
    movsd   %xmm10, 0(%rdx)
    movsd   %xmm11, 8(%rdx)
    movsd   %xmm12, 16(%rdx)
    movsd   %xmm13, 24(%rdx)
    movsd   %xmm8, 32(%rdx)
    movsd   %xmm15, 40(%rdx)
    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jnz     1b
    ret
    .size spark_rkupdate, .-spark_rkupdate
    .section .note.GNU-stack,"",@progbits
