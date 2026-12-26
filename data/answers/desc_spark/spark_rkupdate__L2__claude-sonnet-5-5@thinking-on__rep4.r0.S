    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

    .macro comp off, dest
    movsd   \off(%rsi), %xmm10
    mulsd   %xmm8, %xmm10
    movsd   \off(%rdx), %xmm11
    mulsd   %xmm9, %xmm11
    mulsd   %xmm2, %xmm10
    mulsd   %xmm3, %xmm11
    addsd   %xmm11, %xmm10
    movsd   (40+\off)(%rcx), %xmm11
    subsd   \off(%rcx), %xmm11
    divsd   %xmm1, %xmm11
    mulsd   %xmm4, %xmm11
    subsd   %xmm11, %xmm10
    movapd  %xmm10, \dest
    .endm

spark_rkupdate:
    testq   %rdi, %rdi
    jle     .Ldone
    mulsd   %xmm0, %xmm4            # theta = c3*dt
    movq    $0x3fe0000000000000, %rax
    movq    %rax, %xmm7             # 0.5
.Lloop:
    movsd   (%rsi), %xmm8           # rho0
    movsd   (%rdx), %xmm9           # rho_s
    # mass
    movapd  %xmm8, %xmm12
    mulsd   %xmm2, %xmm12
    movapd  %xmm9, %xmm10
    mulsd   %xmm3, %xmm10
    addsd   %xmm10, %xmm12
    movsd   40(%rcx), %xmm11
    subsd   (%rcx), %xmm11
    divsd   %xmm1, %xmm11
    mulsd   %xmm4, %xmm11
    subsd   %xmm11, %xmm12
    maxsd   %xmm5, %xmm12           # rho+ (max(rho~, rho_min))
    # momenta and energy
    comp    8, %xmm13
    comp    16, %xmm14
    comp    24, %xmm15
    comp    32, %xmm0
    divsd   %xmm12, %xmm13
    divsd   %xmm12, %xmm14
    divsd   %xmm12, %xmm15
    divsd   %xmm12, %xmm0
    maxsd   %xmm6, %xmm0            # q+
    movapd  %xmm13, %xmm10
    mulsd   %xmm13, %xmm10
    movapd  %xmm14, %xmm11
    mulsd   %xmm14, %xmm11
    addsd   %xmm11, %xmm10
    movapd  %xmm15, %xmm11
    mulsd   %xmm15, %xmm11
    addsd   %xmm11, %xmm10
    mulsd   %xmm7, %xmm10           # k+
    movapd  %xmm0, %xmm11
    subsd   %xmm10, %xmm11
    maxsd   %xmm6, %xmm11           # e+
    movsd   %xmm12, (%rdx)
    movsd   %xmm13, 8(%rdx)
    movsd   %xmm14, 16(%rdx)
    movsd   %xmm15, 24(%rdx)
    movsd   %xmm0, 32(%rdx)
    movsd   %xmm11, 40(%rdx)
    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jnz     .Lloop
.Ldone:
    ret
    .size spark_rkupdate, .-spark_rkupdate
    .section .note.GNU-stack,"",@progbits
