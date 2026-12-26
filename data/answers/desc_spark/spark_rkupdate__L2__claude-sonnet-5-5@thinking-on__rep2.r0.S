    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

# rdi=n, rsi=s0, rdx=s, rcx=flux
# xmm0=dt, xmm1=dx, xmm2=c1(a), xmm3=c2(b), xmm4=c3(c), xmm5=smalldens, xmm6=smalle

    .macro MASS dst
    movsd   (%rsi), \dst
    mulsd   %xmm2, \dst
    movsd   %xmm9, %xmm15
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, \dst
    movsd   40(%rcx), %xmm15
    subsd   (%rcx), %xmm15
    divsd   %xmm1, %xmm15
    mulsd   %xmm7, %xmm15
    subsd   %xmm15, \dst
    .endm

    .macro COMP w, dst
    movsd   8*\w(%rsi), \dst
    mulsd   %xmm8, \dst
    mulsd   %xmm2, \dst
    movsd   8*\w(%rdx), %xmm15
    mulsd   %xmm9, %xmm15
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, \dst
    movsd   40+8*\w(%rcx), %xmm15
    subsd   8*\w(%rcx), %xmm15
    divsd   %xmm1, %xmm15
    mulsd   %xmm7, %xmm15
    subsd   %xmm15, \dst
    .endm

spark_rkupdate:
    testq   %rdi, %rdi
    jle     3f
    mulsd   %xmm0, %xmm4
    movapd  %xmm4, %xmm7          # theta
    movabsq $0x3fe0000000000000, %rax
    movq    %rax, %xmm0           # 0.5
1:
    movsd   (%rsi), %xmm8         # rho0
    movsd   (%rdx), %xmm9         # rho
    # mass: a*rho0 + b*rho - theta*DF
    movsd   %xmm8, %xmm14
    mulsd   %xmm2, %xmm14
    movsd   %xmm9, %xmm15
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm14
    movsd   40(%rcx), %xmm15
    subsd   (%rcx), %xmm15
    divsd   %xmm1, %xmm15
    mulsd   %xmm7, %xmm15
    subsd   %xmm15, %xmm14
    COMP 1, %xmm10
    COMP 2, %xmm11
    COMP 3, %xmm12
    COMP 4, %xmm13
    maxsd   %xmm5, %xmm14         # rho+
    divsd   %xmm14, %xmm10
    divsd   %xmm14, %xmm11
    divsd   %xmm14, %xmm12
    divsd   %xmm14, %xmm13
    maxsd   %xmm6, %xmm13         # q+
    movapd  %xmm10, %xmm8
    mulsd   %xmm10, %xmm8
    movapd  %xmm11, %xmm9
    mulsd   %xmm11, %xmm9
    addsd   %xmm9, %xmm8
    movapd  %xmm12, %xmm9
    mulsd   %xmm12, %xmm9
    addsd   %xmm9, %xmm8
    mulsd   %xmm0, %xmm8          # k
    movapd  %xmm13, %xmm9
    subsd   %xmm8, %xmm9
    maxsd   %xmm6, %xmm9          # e+
    movsd   %xmm14, (%rdx)
    movsd   %xmm10, 8(%rdx)
    movsd   %xmm11, 16(%rdx)
    movsd   %xmm12, 24(%rdx)
    movsd   %xmm13, 32(%rdx)
    movsd   %xmm9, 40(%rdx)
    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jnz     1b
3:
    ret
    .size spark_rkupdate, .-spark_rkupdate
    .section .note.GNU-stack,"",@progbits
