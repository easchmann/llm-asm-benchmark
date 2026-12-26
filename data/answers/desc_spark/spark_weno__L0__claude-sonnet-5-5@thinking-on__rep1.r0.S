    .text
    .globl spark_weno
    .type spark_weno, @function

# poly dst, sa, sb, sc, ca, cb, cc  (temp xmm15)
.macro POLY dst, sa, sb, sc, ca, cb, cc
    movapd  \sa, \dst
    mulsd   \ca(%rip), \dst
    movapd  \sb, %xmm15
    mulsd   \cb(%rip), %xmm15
    addsd   %xmm15, \dst
    movapd  \sc, %xmm15
    mulsd   \cc(%rip), %xmm15
    addsd   %xmm15, \dst
.endm

# s0..s4 = xmm4..xmm8 ; result in xmm1
.macro WENO w1, w2, w3, a0,a1,a2, b0,b1,b2, c0,c1,c2
    movapd  %xmm9, %xmm12
    mulsd   \w1(%rip), %xmm12
    movapd  %xmm10, %xmm13
    mulsd   \w2(%rip), %xmm13
    movapd  %xmm11, %xmm14
    mulsd   \w3(%rip), %xmm14
    movapd  %xmm12, %xmm15
    addsd   %xmm13, %xmm15
    addsd   %xmm14, %xmm15
    movsd   k_one(%rip), %xmm0
    divsd   %xmm15, %xmm0
    mulsd   %xmm0, %xmm12
    mulsd   %xmm0, %xmm13
    mulsd   %xmm0, %xmm14
.endm

spark_weno:
    movsd   %xmm0, -8(%rsp)
    movsd   %xmm1, -16(%rsp)
    xorl    %r9d, %r9d
    testq   %rdi, %rdi
    jle     .Ldone
.Lcell:
    movsd   (%rdx), %xmm2
    movsd   k_one(%rip), %xmm3
    subsd   %xmm2, %xmm3
    xorl    %eax, %eax
.Lvar:
    movsd   (%rsi,%rax), %xmm4
    movsd   56(%rsi,%rax), %xmm5
    movsd   112(%rsi,%rax), %xmm6
    movsd   168(%rsi,%rax), %xmm7
    movsd   224(%rsi,%rax), %xmm8
    # b1
    movapd  %xmm5, %xmm12
    addsd   %xmm12, %xmm12
    movapd  %xmm4, %xmm13
    subsd   %xmm12, %xmm13
    addsd   %xmm6, %xmm13
    mulsd   %xmm13, %xmm13
    mulsd   k_1312(%rip), %xmm13
    movapd  %xmm5, %xmm12
    mulsd   k_four(%rip), %xmm12
    movapd  %xmm4, %xmm14
    subsd   %xmm12, %xmm14
    movapd  %xmm6, %xmm12
    mulsd   k_three(%rip), %xmm12
    addsd   %xmm12, %xmm14
    mulsd   %xmm14, %xmm14
    mulsd   k_quarter(%rip), %xmm14
    addsd   %xmm14, %xmm13
    movapd  %xmm13, %xmm9
    # b2
    movapd  %xmm6, %xmm12
    addsd   %xmm12, %xmm12
    movapd  %xmm5, %xmm13
    subsd   %xmm12, %xmm13
    addsd   %xmm7, %xmm13
    mulsd   %xmm13, %xmm13
    mulsd   k_1312(%rip), %xmm13
    movapd  %xmm5, %xmm14
    subsd   %xmm7, %xmm14
    mulsd   %xmm14, %xmm14
    mulsd   k_quarter(%rip), %xmm14
    addsd   %xmm14, %xmm13
    movapd  %xmm13, %xmm10
    # b3
    movapd  %xmm7, %xmm12
    addsd   %xmm12, %xmm12
    movapd  %xmm6, %xmm13
    subsd   %xmm12, %xmm13
    addsd   %xmm8, %xmm13
    mulsd   %xmm13, %xmm13
    mulsd   k_1312(%rip), %xmm13
    movapd  %xmm6, %xmm14
    mulsd   k_three(%rip), %xmm14
    movapd  %xmm7, %xmm12
    mulsd   k_four(%rip), %xmm12
    subsd   %xmm12, %xmm14
    addsd   %xmm8, %xmm14
    mulsd   %xmm14, %xmm14
    mulsd   k_quarter(%rip), %xmm14
    addsd   %xmm14, %xmm13
    movapd  %xmm13, %xmm11
    # tau
    movapd  %xmm9, %xmm12
    subsd   %xmm11, %xmm12
    andpd   k_absmask(%rip), %xmm12
    addsd   k_eps(%rip), %xmm9
    movapd  %xmm12, %xmm13
    divsd   %xmm9, %xmm13
    addsd   k_one(%rip), %xmm13
    movapd  %xmm13, %xmm9
    addsd   k_eps(%rip), %xmm10
    movapd  %xmm12, %xmm13
    divsd   %xmm10, %xmm13
    addsd   k_one(%rip), %xmm13
    movapd  %xmm13, %xmm10
    addsd   k_eps(%rip), %xmm11
    movapd  %xmm12, %xmm13
    divsd   %xmm11, %xmm13
    addsd   k_one(%rip), %xmm13
    movapd  %xmm13, %xmm11
    # up
    WENO k_p1, k_p6, k_p3, 0,0,0, 0,0,0, 0,0,0
    POLY %xmm1, %xmm4, %xmm5, %xmm6, k_2_6, k_m7_6, k_11_6
    mulsd   %xmm12, %xmm1
    POLY %xmm12, %xmm5, %xmm6, %xmm7, k_m1_6, k_5_6, k_2_6
    mulsd   %xmm13, %xmm12
    addsd   %xmm12, %xmm1
    POLY %xmm13, %xmm6, %xmm7, %xmm8, k_2_6, k_5_6, k_m1_6
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm1
    mulsd   %xmm2, %xmm1
    movapd  %xmm6, %xmm12
    mulsd   %xmm3, %xmm12
    addsd   %xmm12, %xmm1
    movsd   %xmm1, -24(%rsp)
    # um
    WENO k_p3, k_p6, k_p1, 0,0,0, 0,0,0, 0,0,0
    POLY %xmm1, %xmm4, %xmm5, %xmm6, k_m1_6, k_5_6, k_2_6
    mulsd   %xmm12, %xmm1
    POLY %xmm12, %xmm5, %xmm6, %xmm7, k_2_6, k_5_6, k_m1_6
    mulsd   %xmm13, %xmm12
    addsd   %xmm12, %xmm1
    POLY %xmm13, %xmm6, %xmm7, %xmm8, k_11_6, k_m7_6, k_2_6
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm1
    mulsd   %xmm2, %xmm1
    movapd  %xmm6, %xmm12
    mulsd   %xmm3, %xmm12
    addsd   %xmm12, %xmm1
    # limiter
    movsd   -24(%rsp), %xmm12
    movapd  %xmm12, %xmm13
    subsd   %xmm6, %xmm13
    movapd  %xmm6, %xmm14
    subsd   %xmm1, %xmm14
    mulsd   %xmm14, %xmm13
    xorpd   %xmm15, %xmm15
    cmplesd %xmm15, %xmm13
    vblendvpd %xmm13, %xmm6, %xmm12, %xmm12
    vblendvpd %xmm13, %xmm6, %xmm1, %xmm1
    movsd   %xmm12, (%r8,%rax)
    movsd   %xmm1, (%rcx,%rax)
    addq    $8, %rax
    cmpq    $56, %rax
    jne     .Lvar
    # clamps
    movsd   -8(%rsp), %xmm0
    movsd   -16(%rsp), %xmm1
    movsd   (%r8), %xmm4
    maxsd   %xmm0, %xmm4
    movsd   %xmm4, (%r8)
    movsd   32(%r8), %xmm4
    maxsd   %xmm1, %xmm4
    movsd   %xmm4, 32(%r8)
    movsd   (%rcx), %xmm4
    maxsd   %xmm0, %xmm4
    movsd   %xmm4, (%rcx)
    movsd   32(%rcx), %xmm4
    maxsd   %xmm1, %xmm4
    movsd   %xmm4, 32(%rcx)
    addq    $56, %rsi
    addq    $56, %r8
    addq    $56, %rcx
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lcell
.Ldone:
    ret
    .size spark_weno, .-spark_weno

    .section .rodata
    .align 16
k_absmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .align 8
k_one:      .double 1.0
k_four:     .double 4.0
k_three:    .double 3.0
k_quarter:  .double 0.25
k_1312:     .double 1.0833333333333333
k_eps:      .double 1e-36
k_p1:       .double 0.1
k_p6:       .double 0.6
k_p3:       .double 0.3
k_2_6:      .double 0.33333333333333331
k_m7_6:     .double -1.1666666666666667
k_11_6:     .double 1.8333333333333333
k_m1_6:     .double -0.16666666666666666
k_5_6:      .double 0.83333333333333337
    .section .note.GNU-stack,"",@progbits
