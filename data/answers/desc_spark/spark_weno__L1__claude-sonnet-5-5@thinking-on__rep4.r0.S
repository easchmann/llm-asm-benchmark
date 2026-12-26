    .text
    .globl spark_weno
    .type spark_weno,@function
spark_weno:
    # rdi=n rsi=q rdx=flat xmm0=smalldens xmm1=smallpres rcx=qm r8=qp
    movapd  %xmm0, %xmm14
    movapd  %xmm1, %xmm15
    movq    %rdi, %r9
cell_loop:
    movsd   (%rdx), %xmm5
    movsd   %xmm5, -16(%rsp)
    movsd   K_ONE(%rip), %xmm6
    subsd   %xmm5, %xmm6
    movsd   %xmm6, -24(%rsp)
    xorl    %r11d, %r11d
var_loop:
    movsd   (%rsi,%r11,8), %xmm0
    movsd   56(%rsi,%r11,8), %xmm1
    movsd   112(%rsi,%r11,8), %xmm2
    movsd   168(%rsi,%r11,8), %xmm3
    movsd   224(%rsi,%r11,8), %xmm4
    # b1
    movapd  %xmm0, %xmm5
    movapd  %xmm1, %xmm8
    addsd   %xmm8, %xmm8
    subsd   %xmm8, %xmm5
    addsd   %xmm2, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   K_1312(%rip), %xmm5
    movapd  %xmm1, %xmm8
    mulsd   K_4(%rip), %xmm8
    movapd  %xmm0, %xmm9
    subsd   %xmm8, %xmm9
    movapd  %xmm2, %xmm8
    mulsd   K_3(%rip), %xmm8
    addsd   %xmm8, %xmm9
    mulsd   %xmm9, %xmm9
    mulsd   K_025(%rip), %xmm9
    addsd   %xmm9, %xmm5
    # b2
    movapd  %xmm1, %xmm6
    movapd  %xmm2, %xmm8
    addsd   %xmm8, %xmm8
    subsd   %xmm8, %xmm6
    addsd   %xmm3, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   K_1312(%rip), %xmm6
    movapd  %xmm1, %xmm9
    subsd   %xmm3, %xmm9
    mulsd   %xmm9, %xmm9
    mulsd   K_025(%rip), %xmm9
    addsd   %xmm9, %xmm6
    # b3
    movapd  %xmm2, %xmm7
    movapd  %xmm3, %xmm8
    addsd   %xmm8, %xmm8
    subsd   %xmm8, %xmm7
    addsd   %xmm4, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   K_1312(%rip), %xmm7
    movapd  %xmm2, %xmm9
    mulsd   K_3(%rip), %xmm9
    movapd  %xmm3, %xmm8
    mulsd   K_4(%rip), %xmm8
    subsd   %xmm8, %xmm9
    addsd   %xmm4, %xmm9
    mulsd   %xmm9, %xmm9
    mulsd   K_025(%rip), %xmm9
    addsd   %xmm9, %xmm7
    # tau
    movapd  %xmm5, %xmm8
    subsd   %xmm7, %xmm8
    andpd   K_ABS(%rip), %xmm8
    movsd   K_EPS(%rip), %xmm12
    addsd   %xmm12, %xmm5
    addsd   %xmm12, %xmm6
    addsd   %xmm12, %xmm7
    movapd  %xmm8, %xmm9
    divsd   %xmm5, %xmm9
    addsd   K_ONE(%rip), %xmm9
    movapd  %xmm8, %xmm10
    divsd   %xmm6, %xmm10
    addsd   K_ONE(%rip), %xmm10
    movapd  %xmm8, %xmm11
    divsd   %xmm7, %xmm11
    addsd   K_ONE(%rip), %xmm11
    # right weights
    movapd  %xmm9, %xmm5
    mulsd   K_01(%rip), %xmm5
    movapd  %xmm10, %xmm6
    mulsd   K_06(%rip), %xmm6
    movapd  %xmm11, %xmm7
    mulsd   K_03(%rip), %xmm7
    movapd  %xmm5, %xmm8
    addsd   %xmm6, %xmm8
    addsd   %xmm7, %xmm8
    divsd   %xmm8, %xmm5
    divsd   %xmm8, %xmm6
    divsd   %xmm8, %xmm7
    # p1
    movapd  %xmm0, %xmm12
    addsd   %xmm12, %xmm12
    movapd  %xmm1, %xmm13
    mulsd   K_7(%rip), %xmm13
    subsd   %xmm13, %xmm12
    movapd  %xmm2, %xmm13
    mulsd   K_11(%rip), %xmm13
    addsd   %xmm13, %xmm12
    divsd   K_6(%rip), %xmm12
    mulsd   %xmm5, %xmm12
    # p2
    movapd  %xmm2, %xmm13
    mulsd   K_5(%rip), %xmm13
    subsd   %xmm1, %xmm13
    movapd  %xmm3, %xmm8
    addsd   %xmm8, %xmm8
    addsd   %xmm8, %xmm13
    divsd   K_6(%rip), %xmm13
    mulsd   %xmm6, %xmm13
    addsd   %xmm13, %xmm12
    # p3
    movapd  %xmm2, %xmm13
    addsd   %xmm13, %xmm13
    movapd  %xmm3, %xmm8
    mulsd   K_5(%rip), %xmm8
    addsd   %xmm8, %xmm13
    subsd   %xmm4, %xmm13
    divsd   K_6(%rip), %xmm13
    mulsd   %xmm7, %xmm13
    addsd   %xmm13, %xmm12
    movsd   %xmm12, -8(%rsp)
    # left weights
    movapd  %xmm9, %xmm5
    mulsd   K_03(%rip), %xmm5
    movapd  %xmm10, %xmm6
    mulsd   K_06(%rip), %xmm6
    movapd  %xmm11, %xmm7
    mulsd   K_01(%rip), %xmm7
    movapd  %xmm5, %xmm8
    addsd   %xmm6, %xmm8
    addsd   %xmm7, %xmm8
    divsd   %xmm8, %xmm5
    divsd   %xmm8, %xmm6
    divsd   %xmm8, %xmm7
    # p1
    movapd  %xmm1, %xmm12
    mulsd   K_5(%rip), %xmm12
    subsd   %xmm0, %xmm12
    movapd  %xmm2, %xmm13
    addsd   %xmm13, %xmm13
    addsd   %xmm13, %xmm12
    divsd   K_6(%rip), %xmm12
    mulsd   %xmm5, %xmm12
    # p2
    movapd  %xmm1, %xmm13
    addsd   %xmm13, %xmm13
    movapd  %xmm2, %xmm8
    mulsd   K_5(%rip), %xmm8
    addsd   %xmm8, %xmm13
    subsd   %xmm3, %xmm13
    divsd   K_6(%rip), %xmm13
    mulsd   %xmm6, %xmm13
    addsd   %xmm13, %xmm12
    # p3
    movapd  %xmm2, %xmm13
    mulsd   K_11(%rip), %xmm13
    movapd  %xmm3, %xmm8
    mulsd   K_7(%rip), %xmm8
    subsd   %xmm8, %xmm13
    movapd  %xmm4, %xmm8
    addsd   %xmm8, %xmm8
    addsd   %xmm8, %xmm13
    divsd   K_6(%rip), %xmm13
    mulsd   %xmm7, %xmm13
    addsd   %xmm13, %xmm12
    # blend with flat
    movsd   -8(%rsp), %xmm13
    movsd   -16(%rsp), %xmm5
    movsd   -24(%rsp), %xmm6
    mulsd   %xmm5, %xmm13
    mulsd   %xmm5, %xmm12
    movapd  %xmm2, %xmm7
    mulsd   %xmm6, %xmm7
    addsd   %xmm7, %xmm13
    addsd   %xmm7, %xmm12
    # limiter
    movapd  %xmm13, %xmm5
    subsd   %xmm2, %xmm5
    movapd  %xmm2, %xmm6
    subsd   %xmm12, %xmm6
    mulsd   %xmm6, %xmm5
    xorpd   %xmm7, %xmm7
    cmplesd %xmm7, %xmm5
    movapd  %xmm5, %xmm8
    movapd  %xmm8, %xmm6
    andnpd  %xmm13, %xmm6
    movapd  %xmm8, %xmm7
    andpd   %xmm2, %xmm7
    orpd    %xmm7, %xmm6
    movapd  %xmm8, %xmm5
    andnpd  %xmm12, %xmm5
    andpd   %xmm2, %xmm8
    orpd    %xmm8, %xmm5
    movsd   %xmm6, (%r8,%r11,8)
    movsd   %xmm5, (%rcx,%r11,8)
    incq    %r11
    cmpq    $7, %r11
    jne     var_loop
    # clamps
    movsd   (%r8), %xmm0
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, (%r8)
    movsd   (%rcx), %xmm0
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, (%rcx)
    movsd   32(%r8), %xmm0
    maxsd   %xmm15, %xmm0
    movsd   %xmm0, 32(%r8)
    movsd   32(%rcx), %xmm0
    maxsd   %xmm15, %xmm0
    movsd   %xmm0, 32(%rcx)
    addq    $56, %rsi
    addq    $56, %rcx
    addq    $56, %r8
    addq    $8, %rdx
    decq    %r9
    jnz     cell_loop
    ret
    .size spark_weno,.-spark_weno

    .section .rodata
    .p2align 4
K_ABS:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff
K_1312: .double 1.08333333333333333333
K_025:  .double 0.25
K_ONE:  .double 1.0
K_EPS:  .double 1e-36
K_01:   .double 0.1
K_06:   .double 0.6
K_03:   .double 0.3
K_3:    .double 3.0
K_4:    .double 4.0
K_5:    .double 5.0
K_6:    .double 6.0
K_7:    .double 7.0
K_11:   .double 11.0
    .section .note.GNU-stack,"",@progbits
