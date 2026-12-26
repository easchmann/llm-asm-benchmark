```asm
    .text
    .p2align 4
    .globl ni_faceflux
    .type ni_faceflux,@function

    .equ L_HYBRID, -48
    .equ L_TINY,   -56
    .equ L_SD,     -64
    .equ L_SP,     -72
    .equ L_CV,     -80
    .equ L_APTR,   -88
    .equ L_CPTR,   -96
    .equ L_SIDE,   -104
    .equ L_FREC,   -112
    .equ L_Q0,     -120

    .equ L_QP,     -192
    .equ L_QM,     -256
    .equ L_LEFT,   -320
    .equ L_RIGHT,  -384
    .equ L_UL,     -432
    .equ L_UR,     -480
    .equ L_FL,     -528
    .equ L_FR,     -576
    .equ L_USTAR,  -624
    .equ L_FFLUX,  -672

    .equ L_EL,     -680
    .equ L_ER,     -688
    .equ L_SL,     -696
    .equ L_SR,     -704
    .equ L_QSTAR,  -712
    .equ L_PSTAR,  -720
    .equ L_SS,     -728
    .equ L_NN,     -736
    .equ L_DD,     -744
    .equ L_DEN,    -752
    .equ L_SLSR,   -760
    .equ L_NU,     -768
    .equ L_AP1,    -776
    .equ L_AP2,    -784
    .equ L_AP3,    -792
    .equ L_AM1,    -800
    .equ L_AM2,    -808
    .equ L_AM3,    -816

ni_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $896, %rsp

    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %r8, %r15
    movq    %rcx, L_HYBRID(%rbp)
    movsd   %xmm0, L_TINY(%rbp)
    movsd   %xmm1, L_SD(%rbp)
    movsd   %xmm2, L_SP(%rbp)
    movsd   %xmm3, L_CV(%rbp)

    /* Cell -1, the left cell of face zero. */
    leaq    112(%r13), %rax
    movq    %rax, L_APTR(%rbp)
    xorl    %ebx, %ebx

.L_face_loop:
    movq    $0, L_SIDE(%rbp)
    movq    L_APTR(%rbp), %rax
    movq    %rax, L_CPTR(%rbp)

.L_cell_loop:
    movq    L_CPTR(%rbp), %r10

    /* Pressure flattening for the current cell. */
    movsd   88(%r10), %xmm0
    subsd   -24(%r10), %xmm0
    andpd   C_ABSMASK(%rip), %xmm0
    movapd  %xmm0, %xmm3

    movsd   144(%r10), %xmm1
    subsd   -80(%r10), %xmm1
    andpd   C_ABSMASK(%rip), %xmm1
    movsd   C_ETA(%rip), %xmm2
    maxsd   %xmm1, %xmm2
    divsd   %xmm2, %xmm0

    movsd   40(%r10), %xmm2
    mulsd   32(%r10), %xmm2
    divsd   %xmm2, %xmm3

    movsd   C_085(%rip), %xmm1
    subsd   %xmm0, %xmm1
    divsd   C_01(%rip), %xmm1
    minsd   C_1(%rip), %xmm1
    xorpd   %xmm4, %xmm4
    maxsd   %xmm4, %xmm1

    movsd   64(%r10), %xmm0
    ucomisd 8(%r10), %xmm0
    jnb     .L_flatten_one

    movsd   C_075(%rip), %xmm0
    subsd   %xmm3, %xmm0
    divsd   C_05(%rip), %xmm0
    minsd   C_1(%rip), %xmm0
    maxsd   %xmm0, %xmm1
    jmp     .L_flatten_store

.L_flatten_one:
    movsd   C_1(%rip), %xmm1

.L_flatten_store:
    movsd   %xmm1, L_FREC(%rbp)

    /* Reconstruct all seven variables in both directions. */
    xorl    %r11d, %r11d

.L_variable_loop:
    movsd   0(%r10,%r11), %xmm7
    movsd   %xmm7, L_Q0(%rbp)

    /* beta1 */
    movsd   -112(%r10,%r11), %xmm0
    movsd   -56(%r10,%r11), %xmm1

    movapd  %xmm0, %xmm2
    subsd   %xmm1, %xmm2
    subsd   %xmm1, %xmm2
    addsd   %xmm7, %xmm2

    movapd  %xmm0, %xmm3
    movapd  %xmm1, %xmm5
    mulsd   C_4(%rip), %xmm5
    subsd   %xmm5, %xmm3
    movapd  %xmm7, %xmm5
    mulsd   C_3(%rip), %xmm5
    addsd   %xmm5, %xmm3

    mulsd   %xmm2, %xmm2
    mulsd   C_13_12(%rip), %xmm2
    mulsd   %xmm3, %xmm3
    mulsd   C_025(%rip), %xmm3
    addsd   %xmm3, %xmm2
    movapd  %xmm2, %xmm4

    /* beta2 */
    movsd   56(%r10,%r11), %xmm0
    movapd  %xmm1, %xmm2
    subsd   %xmm7, %xmm2
    subsd   %xmm7, %xmm2
    addsd   %xmm0, %xmm2

    movapd  %xmm1, %xmm3
    subsd   %xmm0, %xmm3

    mulsd   %xmm2, %xmm2
    mulsd   C_13_12(%rip), %xmm2
    mulsd   %xmm3, %xmm3
    mulsd   C_025(%rip), %xmm3
    addsd   %xmm3, %xmm2
    movapd  %xmm2, %xmm5

    /* beta3 */
    movsd   112(%r10,%r11), %xmm0
    movsd   56(%r10,%r11), %xmm1

    movapd  %xmm7, %xmm2
    subsd   %xmm1, %xmm2
    subsd   %xmm1, %xmm2
    addsd   %xmm0, %xmm2

    movapd  %xmm7, %xmm3
    mulsd   C_3(%rip), %xmm3
    movapd  %xmm1, %xmm6
    mulsd   C_4(%rip), %xmm6
    subsd   %xmm6, %xmm3
    addsd   %xmm0, %xmm3

    mulsd   %xmm2, %xmm2
    mulsd   C_13_12(%rip), %xmm2
    mulsd   %xmm3, %xmm3
    mulsd   C_025(%rip), %xmm3
    addsd   %xmm3, %xmm2
    movapd  %xmm2, %xmm6

    /* tau5 and the six unnormalized nonlinear weights. */
    movapd  %xmm4, %xmm0
    subsd   %xmm6, %xmm0
    andpd   C_ABSMASK(%rip), %xmm0
    xorpd   %xmm8, %xmm8
    xorpd   %xmm9, %xmm9

    movapd  %xmm4, %xmm1
    addsd   C_EPS(%rip), %xmm1
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    addsd   C_1(%rip), %xmm2
    movapd  %xmm2, %xmm3
    mulsd   C_01(%rip), %xmm2
    movsd   %xmm2, L_AP1(%rbp)
    addsd   %xmm2, %xmm8
    mulsd   C_03(%rip), %xmm3
    movsd   %xmm3, L_AM1(%rbp)
    addsd   %xmm3, %xmm9

    movapd  %xmm5, %xmm1
    addsd   C_EPS(%rip), %xmm1
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    addsd   C_1(%rip), %xmm2
    movapd  %xmm2, %xmm3
    mulsd   C_06(%rip), %xmm2
    movsd   %xmm2, L_AP2(%rbp)
    addsd   %xmm2, %xmm8
    mulsd   C_06(%rip), %xmm3
    movsd   %xmm3, L_AM2(%rbp)
    addsd   %xmm3, %xmm9

    movapd  %xmm6, %xmm1
    addsd   C_EPS(%rip), %xmm1
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    addsd   C_1(%rip), %xmm2
    movapd  %xmm2, %xmm3
    mulsd   C_03(%rip), %xmm2
    movsd   %xmm2, L_AP3(%rbp)
    addsd   %xmm2, %xmm8
    mulsd   C_01(%rip), %xmm3
    movsd   %xmm3, L_AM3(%rbp)
    addsd   %xmm3, %xmm9

    xorpd   %xmm12, %xmm12
    xorpd   %xmm13, %xmm13

    /* P1 and M1 */
    movsd   -112(%r10,%r11), %xmm10
    mulsd   C_1_3(%rip), %xmm10
    movsd   -56(%r10,%r11), %xmm15
    mulsd   C_N7_6(%rip), %xmm15
    addsd   %xmm15, %xmm10
    movsd   L_Q0(%rbp), %xmm15
    mulsd   C_11_6(%rip), %xmm15
    addsd   %xmm15, %xmm10

    movsd   -112(%r10,%r11), %xmm11
    mulsd   C_N1_6(%rip), %xmm11
    movsd   -56(%r10,%r11), %xmm15
    mulsd   C_5_6(%rip), %xmm15
    addsd   %xmm15, %xmm11
    movsd   L_Q0(%rbp), %xmm15
    mulsd   C_1_3(%rip), %xmm15
    addsd   %xmm15, %xmm11

    mulsd   L_AP1(%rbp), %xmm10
    addsd   %xmm10, %xmm12
    mulsd   L_AM1(%rbp), %xmm11
    addsd   %xmm11, %xmm13

    /* P2 and M2 */
    movsd   -56(%r10,%r11), %xmm10
    mulsd   C_N1_6(%rip), %xmm10
    movsd   L_Q0(%rbp), %xmm15
    mulsd   C_5_6(%rip), %xmm15
    addsd   %xmm15, %xmm10
    movsd   56(%r10,%r11), %xmm15
    mulsd   C_1_3(%rip), %xmm15
    addsd   %xmm15, %xmm10

    movsd   -56(%r10,%r11), %xmm11
    mulsd   C_1_3(%rip), %xmm11
    movsd   L_Q0(%rbp), %xmm15
    mulsd   C_5_6(%rip), %xmm15
    addsd   %xmm15, %xmm11
    movsd   56(%r10,%r11), %xmm15
    mulsd   C_N1_6(%rip), %xmm15
    addsd   %xmm15, %xmm11

    mulsd   L_AP2(%rbp), %xmm10
    addsd   %xmm10, %xmm12
    mulsd   L_AM2(%rbp), %xmm11
    addsd   %xmm11, %xmm13

    /* P3 and M3 */
    movsd   L_Q0(%rbp), %xmm10
    mulsd   C_1_3(%rip), %xmm10
    movsd   56(%r10,%r11), %xmm15
    mulsd   C_5_6(%rip), %xmm15
    addsd   %xmm15, %xmm10
    movsd   112(%r10,%r11), %xmm15
    mulsd   C_N1_6(%rip), %xmm15
    addsd   %xmm15, %xmm10

    movsd   L_Q0(%rbp), %xmm11
    mulsd   C_11_6(%rip), %xmm11
    movsd   56(%r10,%r11), %xmm15
    mulsd   C_N7_6(%rip), %xmm15
    addsd   %xmm15, %xmm11
    movsd   112(%r10,%r11), %xmm15
    mulsd   C_1_3(%rip), %xmm15
    addsd   %xmm15, %xmm11

    mulsd   L_AP3(%rbp), %xmm10
    addsd   %xmm10, %xmm12
    mulsd   L_AM3(%rbp), %xmm11
    addsd   %xmm11, %xmm13

    divsd   %xmm8, %xmm12
    divsd   %xmm9, %xmm13

    /* Flattening blend. */
    movsd   L_FREC(%rbp), %xmm14
    movsd   L_Q0(%rbp), %xmm15
    subsd   %xmm15, %xmm12
    mulsd   %xmm14, %xmm12
    addsd   %xmm15, %xmm12
    subsd   %xmm15, %xmm13
    mulsd   %xmm14, %xmm13
    addsd   %xmm15, %xmm13

    /* Monotonicity safeguard. */
    movapd  %xmm12, %xmm0
    subsd   %xmm15, %xmm0
    movapd  %xmm15, %xmm1
    subsd   %xmm13, %xmm1
    mulsd   %xmm1, %xmm0
    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm0
    ja      .L_reconstruction_keep
    movapd  %xmm15, %xmm12
    movapd  %xmm15, %xmm13

.L_reconstruction_keep:
    movsd   %xmm12, L_QP(%rbp,%r11)
    movsd   %xmm13, L_QM(%rbp,%r11)

    addq    $8, %r11
    cmpq    $56, %r11
    jne     .L_variable_loop

    cmpq    $0, L_SIDE(%rbp)
    jne     .L_second_cell_done

    /* Q+ of cell A becomes the left face state. */
    xorl    %r11d, %r11d
.L_copy_left:
    movsd   L_QP(%rbp,%r11), %xmm0
    movsd   %xmm0, L_LEFT(%rbp,%r11)
    addq    $8, %r11
    cmpq    $56, %r11
    jne     .L_copy_left

    movq    $1, L_SIDE(%rbp)
    movq    L_APTR(%rbp), %rax
    addq    $56, %rax
    movq    %rax, L_CPTR(%rbp)
    jmp     .L_cell_loop

.L_second_cell_done:
    /* Q- of cell B becomes the right face state. */
    xorl    %r11d, %r11d
.L_copy_right:
    movsd   L_QM(%rbp,%r11), %xmm0
    movsd   %xmm0, L_RIGHT(%rbp,%r11)
    addq    $8, %r11
    cmpq    $56, %r11
    jne     .L_copy_right

    /* Positivity floors on the reconstructed states. */
    movsd   L_SD(%rbp), %xmm0
    maxsd   L_LEFT(%rbp), %xmm0
    movsd   %xmm0, L_LEFT(%rbp)
    movsd   L_SP(%rbp), %xmm0
    maxsd   L_LEFT+32(%rbp), %xmm0
    movsd   %xmm0, L_LEFT+32(%rbp)

    movsd   L_SD(%rbp), %xmm0
    maxsd   L_RIGHT(%rbp), %xmm0
    movsd   %xmm0, L_RIGHT(%rbp)
    movsd   L_SP(%rbp), %xmm0
    maxsd   L_RIGHT+32(%rbp), %xmm0
    movsd   %xmm0, L_RIGHT+32(%rbp)

    /* Small-state cutoff.  The floors make all four values positive. */
    movsd   L_LEFT(%rbp), %xmm0
    minsd   L_LEFT+32(%rbp), %xmm0
    minsd   L_RIGHT(%rbp), %xmm0
    minsd   L_RIGHT+32(%rbp), %xmm0
    ucomisd L_TINY(%rbp), %xmm0
    jb      .L_zero_riemann

    /* Left conservative state and physical flux. */
    movsd   L_LEFT(%rbp), %xmm0
    movsd   L_LEFT+8(%rbp), %xmm1
    movsd   L_LEFT+16(%rbp), %xmm2
    movsd   L_LEFT+24(%rbp), %xmm3

    movsd   %xmm0, L_UL(%rbp)
    movapd  %xmm0, %xmm4
    mulsd   %xmm1, %xmm4
    movsd   %xmm4, L_UL+8(%rbp)
    movsd   %xmm4, L_FL(%rbp)

    movapd  %xmm0, %xmm5
    mulsd   %xmm2, %xmm5
    movsd   %xmm5, L_UL+16(%rbp)
    movapd  %xmm0, %xmm5
    mulsd   %xmm3, %xmm5
    movsd   %xmm5, L_UL+24(%rbp)

    movapd  %xmm4, %xmm5
    mulsd   %xmm1, %xmm5
    addsd   L_LEFT+32(%rbp), %xmm5
    movsd   %xmm5, L_FL+8(%rbp)
    movapd  %xmm4, %xmm5
    mulsd   %xmm2, %xmm5
    movsd   %xmm5, L_FL+16(%rbp)
    movapd  %xmm4, %xmm5
    mulsd   %xmm3, %xmm5
    movsd   %xmm5, L_FL+24(%rbp)

    movapd  %xmm1, %xmm4
    mulsd   %xmm1, %xmm4
    movapd  %xmm2, %xmm5
    mulsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm4
    movapd  %xmm3, %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    mulsd   %xmm0, %xmm4
    mulsd   C_05(%rip), %xmm4
    addsd   L_LEFT+48(%rbp), %xmm4
    movsd   %xmm4, L_EL(%rbp)
    movsd   %xmm4, L_UL+32(%rbp)
    addsd   L_LEFT+32(%rbp), %xmm4
    mulsd   %xmm1, %xmm4
    movsd   %xmm4, L_FL+32(%rbp)

    /* Right conservative state and physical flux. */
    movsd   L_RIGHT(%rbp), %xmm0
    movsd   L_RIGHT+8(%rbp), %xmm1
    movsd   L_RIGHT+16(%rbp), %xmm2
    movsd   L_RIGHT+24(%rbp), %xmm3

    movsd   %xmm0, L_UR(%rbp)
    movapd  %xmm0, %xmm4
    mulsd   %xmm1, %xmm4
    movsd   %xmm4, L_UR+8(%rbp)
    movsd   %xmm4, L_FR(%rbp)

    movapd  %xmm0, %xmm5
    mulsd   %xmm2, %xmm5
    movsd   %xmm5, L_UR+16(%rbp)
    movapd  %xmm0, %xmm5
    mulsd   %xmm3, %xmm5
    movsd   %xmm5, L_UR+24(%rbp)

    movapd  %xmm4, %xmm5
    mulsd   %xmm1, %xmm5
    addsd   L_RIGHT+32(%rbp), %xmm5
    movsd   %xmm5, L_FR+8(%rbp)
    movapd  %xmm4, %xmm5
    mulsd   %xmm2, %xmm5
    movsd   %xmm5, L_FR+16(%rbp)
    movapd  %xmm4, %xmm5
    mulsd   %xmm3, %xmm5
    movsd   %xmm5, L_FR+24(%rbp)

    movapd  %xmm1, %xmm4
    mulsd   %xmm1, %xmm4
    movapd  %xmm2, %xmm5
    mulsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm4
    movapd  %xmm3, %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    mulsd   %xmm0, %xmm4
    mulsd   C_05(%rip), %xmm4
    addsd   L_RIGHT+48(%rbp), %xmm4
    movsd   %xmm4, L_ER(%rbp)
    movsd   %xmm4, L_UR+32(%rbp)
    addsd   L_RIGHT+32(%rbp), %xmm4
    mulsd   %xmm1, %xmm4
    movsd   %xmm4, L_FR+32(%rbp)

    /* Acoustic signal speeds. */
    movsd   L_LEFT+40(%rbp), %xmm0
    mulsd   L_LEFT+32(%rbp), %xmm0
    divsd   L_LEFT(%rbp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   L_LEFT+8(%rbp), %xmm2
    subsd   %xmm0, %xmm2
    movsd   L_LEFT+8(%rbp), %xmm3
    addsd   %xmm0, %xmm3

    movsd   L_RIGHT+40(%rbp), %xmm0
    mulsd   L_RIGHT+32(%rbp), %xmm0
    divsd   L_RIGHT(%rbp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   L_RIGHT+8(%rbp), %xmm4
    subsd   %xmm0, %xmm4
    minsd   %xmm4, %xmm2
    movsd   L_RIGHT+8(%rbp), %xmm4
    addsd   %xmm0, %xmm4
    maxsd   %xmm4, %xmm3

    movsd   %xmm2, L_SL(%rbp)
    movsd   %xmm3, L_SR(%rbp)

    /* Select hybrid HLL only at marked shocks. */
    cmpq    $0, L_HYBRID(%rbp)
    je      .L_hllc
    movq    (%r14,%rbx,8), %rax
    orq     8(%r14,%rbx,8), %rax
    testq   %rax, %rax
    jne     .L_hybrid_hll

.L_hllc:
    /* Contact speed q*. */
    movsd   L_SR(%rbp), %xmm0
    subsd   L_RIGHT+8(%rbp), %xmm0
    movsd   L_SL(%rbp), %xmm1
    subsd   L_LEFT+8(%rbp), %xmm1

    movsd   L_UR+8(%rbp), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   L_UL+8(%rbp), %xmm3
    mulsd   %xmm1, %xmm3
    subsd   %xmm3, %xmm2
    addsd   L_LEFT+32(%rbp), %xmm2
    subsd   L_RIGHT+32(%rbp), %xmm2

    movsd   L_RIGHT(%rbp), %xmm4
    mulsd   %xmm0, %xmm4
    movsd   L_LEFT(%rbp), %xmm5
    mulsd   %xmm1, %xmm5
    subsd   %xmm5, %xmm4
    divsd   %xmm4, %xmm2
    movsd   %xmm2, L_QSTAR(%rbp)

    /* p* from the left state. */
    subsd   L_LEFT+8(%rbp), %xmm2
    mulsd   %xmm1, %xmm2
    mulsd   L_LEFT(%rbp), %xmm2
    addsd   L_LEFT+32(%rbp), %xmm2
    movsd   %xmm2, L_PSTAR(%rbp)

    xorpd   %xmm0, %xmm0
    movsd
