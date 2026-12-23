    .text
    .globl spark_weno
    .type spark_weno,@function
spark_weno:
    movsd   %xmm0, -8(%rsp)
    movsd   %xmm1, -16(%rsp)
    leaq    112(%rsi), %r9
1:                                  # cell loop
    movsd   (%rdx), %xmm15
    xorl    %r10d, %r10d
2:                                  # variable loop
    movsd   -112(%r9), %xmm2
    movsd   -56(%r9), %xmm3
    movsd   (%r9), %xmm4
    movsd   56(%r9), %xmm5
    movsd   112(%r9), %xmm6
    # beta1
    movapd  %xmm2, %xmm7
    addsd   %xmm4, %xmm7
    movapd  %xmm3, %xmm8
    addsd   %xmm8, %xmm8
    subsd   %xmm8, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   C13(%rip), %xmm7
    movapd  %xmm2, %xmm9
    movapd  %xmm8, %xmm10
    addsd   %xmm10, %xmm10
    subsd   %xmm10, %xmm9
    movapd  %xmm4, %xmm10
    mulsd   C3(%rip), %xmm10
    addsd   %xmm10, %xmm9
    mulsd   %xmm9, %xmm9
    mulsd   C025(%rip), %xmm9
    addsd   %xmm9, %xmm7
    # beta2
    movapd  %xmm3, %xmm8
    addsd   %xmm5, %xmm8
    movapd  %xmm4, %xmm9
    addsd   %xmm9, %xmm9
    subsd   %xmm9, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   C13(%rip), %xmm8
    movapd  %xmm3, %xmm9
    subsd   %xmm5, %xmm9
    mulsd   %xmm9, %xmm9
    mulsd   C025(%rip), %xmm9
    addsd   %xmm9, %xmm8
    # beta3
    movapd  %xmm4, %xmm9
    addsd   %xmm6, %xmm9
    movapd  %xmm5, %xmm10
    addsd   %xmm10, %xmm10
    subsd   %xmm10, %xmm9
    mulsd   %xmm9, %xmm9
    mulsd   C13(%rip), %xmm9
    movapd  %xmm4, %xmm0
    mulsd   C3(%rip), %xmm0
    addsd   %xmm6, %xmm0
    addsd   %xmm10, %xmm10
    subsd   %xmm10, %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   C025(%rip), %xmm0
    addsd   %xmm0, %xmm9
    # tau
    movapd  %xmm7, %xmm10
    subsd   %xmm9, %xmm10
    andpd   ABSM(%rip), %xmm10
    # r_k = 1 + tau/(beta_k+eps)
    movapd  %xmm10, %xmm11
    addsd   EPS(%rip), %xmm7
    divsd   %xmm7, %xmm11
    addsd   ONE(%rip), %xmm11
    movapd  %xmm10, %xmm12
    addsd   EPS(%rip), %xmm8
    divsd   %xmm8, %xmm12
    addsd   ONE(%rip), %xmm12
    movapd  %xmm10, %xmm13
    addsd   EPS(%rip), %xmm9
    divsd   %xmm9, %xmm13
    addsd   ONE(%rip), %xmm13
    # plus alphas
    movapd  %xmm11, %xmm7
    mulsd   C01(%rip), %xmm7
    movapd  %xmm12, %xmm8
    mulsd   C06(%rip), %xmm8
    movapd  %xmm13, %xmm9
    mulsd   C03(%rip), %xmm9
    movapd  %xmm7, %xmm10
    addsd   %xmm8, %xmm10
    addsd   %xmm9, %xmm10
    # P1
    movapd  %xmm2, %xmm14
    mulsd   C1_3(%rip), %xmm14
    movapd  %xmm3, %xmm0
    mulsd   C7_6(%rip), %xmm0
    subsd   %xmm0, %xmm14
    movapd  %xmm4, %xmm0
    mulsd   C11_6(%rip), %xmm0
    addsd   %xmm0, %xmm14
    mulsd   %xmm7, %xmm14
    # P2
    movapd  %xmm3, %xmm0
    mulsd   C1_6(%rip), %xmm0
    movapd  %xmm4, %xmm1
    mulsd   C5_6(%rip), %xmm1
    subsd   %xmm0, %xmm1
    movapd  %xmm5, %xmm0
    mulsd   C1_3(%rip), %xmm0
    addsd   %xmm0, %xmm1
    mulsd   %xmm8, %xmm1
    addsd   %xmm1, %xmm14
    # P3
    movapd  %xmm4, %xmm0
    mulsd   C1_3(%rip), %xmm0
    movapd  %xmm5, %xmm1
    mulsd   C5_6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm6, %xmm1
    mulsd   C1_6(%rip), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   %xmm9, %xmm0
    addsd   %xmm0, %xmm14
    divsd   %xmm10, %xmm14
    mulsd   %xmm15, %xmm14
    movapd  ONE(%rip), %xmm0
    subsd   %xmm15, %xmm0
    mulsd   %xmm4, %xmm0
    addsd   %xmm0, %xmm14
    movsd   %xmm14, (%r8)
    # minus alphas
    movapd  %xmm11, %xmm7
    mulsd   C03(%rip), %xmm7
    movapd  %xmm12, %xmm8
    mulsd   C06(%rip), %xmm8
    movapd  %xmm13, %xmm9
    mulsd   C01(%rip), %xmm9
    movapd  %xmm7, %xmm10
    addsd   %xmm8, %xmm10
    addsd   %xmm9, %xmm10
    # M1
    movapd  %xmm3, %xmm14
    mulsd   C5_6(%rip), %xmm14
    movapd  %xmm2, %xmm0
    mulsd   C1_6(%rip), %xmm0
    subsd   %xmm0, %xmm14
    movapd  %xmm4, %xmm0
    mulsd   C1_3(%rip), %xmm0
    addsd   %xmm0, %xmm14
    mulsd   %xmm7, %xmm14
    # M2
    movapd  %xmm3, %xmm0
    mulsd   C1_3(%rip), %xmm0
    movapd  %xmm4, %xmm1
    mulsd   C5_6(%rip), %xmm1
    addsd   %xmm0, %xmm1
    movapd  %xmm5, %xmm0
    mulsd   C1_6(%rip), %xmm0
    subsd   %xmm0, %xmm1
    mulsd   %xmm8, %xmm1
    addsd   %xmm1, %xmm14
    # M3
    movapd  %xmm4, %xmm0
    mulsd   C11_6(%rip), %xmm0
    movapd  %xmm5, %xmm1
    mulsd   C7_6(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movapd  %xmm6, %xmm1
    mulsd   C1_3(%rip), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   %xmm9, %xmm0
    addsd   %xmm0, %xmm14
    divsd   %xmm10, %xmm14
    mulsd   %xmm15, %xmm14
    movapd  ONE(%rip), %xmm0
    subsd   %xmm15, %xmm0
    mulsd   %xmm4, %xmm0
    addsd   %xmm0, %xmm14
    # limiter
    movsd   (%r8), %xmm0            # u+
    movapd  %xmm0, %xmm1
    subsd   %xmm4, %xmm1            # u+ - c
    movapd  %xmm4, %xmm7
    subsd   %xmm14, %xmm7           # c - u-
    mulsd   %xmm7, %xmm1
    xorpd   %xmm8, %xmm8
    cmplesd %xmm8, %xmm1            # mask = prod <= 0
    movapd  %xmm1, %xmm10
    andpd   %xmm4, %xmm10           # mask & c
    movapd  %xmm1, %xmm9
    andnpd  %xmm0, %xmm9
    orpd    %xmm10, %xmm9           # u+
    andnpd  %xmm14, %xmm1
    orpd    %xmm10, %xmm1           # u-
    # floors
    cmpl    $0, %r10d
    jne     3f
    movsd   -8(%rsp), %xmm0
    maxsd   %xmm9, %xmm0
    movapd  %xmm0, %xmm9
    movsd   -8(%rsp), %xmm0
    maxsd   %xmm1, %xmm0
    movapd  %xmm0, %xmm1
    jmp     5f
3:
    cmpl    $4, %r10d
    jne     5f
    movsd   -16(%rsp), %xmm0
    maxsd   %xmm9, %xmm0
    movapd  %xmm0, %xmm9
    movsd   -16(%rsp), %xmm0
    maxsd   %xmm1, %xmm0
    movapd  %xmm0, %xmm1
5:
    movsd   %xmm9, (%r8)
    movsd   %xmm1, (%rcx)
    addq    $8, %r9
    addq    $8, %rcx
    addq    $8, %r8
    incl    %r10d
    cmpl    $7, %r10d
    jb      2b
    addq    $8, %rdx
    decq    %rdi
    jnz     1b
    ret
    .size spark_weno,.-spark_weno

    .section .rodata
    .balign 16
ABSM:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .balign 8
ONE:    .double 1.0
EPS:    .double 1e-36
C3:     .double 3.0
C025:   .double 0.25
C13:    .double 1.0833333333333333
C1_3:   .double 0.33333333333333331
C1_6:   .double 0.16666666666666666
C5_6:   .double 0.83333333333333337
C7_6:   .double 1.1666666666666667
C11_6:  .double 1.8333333333333333
C01:    .double 0.1
C03:    .double 0.3
C06:    .double 0.6
    .section .note.GNU-stack,"",@progbits
