/* spark_faceflux: x86-64 SysV AT&T-syntax implementation */

.macro CELLPTR dst, idx
    mov \idx, \dst
    imul $56, \dst
    add %r14, \dst
    add $224, \dst
.endm

/* ---------------- fixed stack-frame offsets (relative to %rbp) ---------------- */
.equ TINY,       -8
.equ SMALLDENS,  -16
.equ SMALLPRES,  -24
.equ CVISC,      -32
.equ FT_BASE,    -40
.equ FC_BASE,    -48
.equ QP_BASE,    -56
.equ QM_BASE,    -64

.equ PM2,   -72
.equ PM1,   -80
.equ P0,    -88
.equ P1A,   -96
.equ P2A,   -104
.equ UM1,   -112
.equ UP1,   -120
.equ GAM0,  -128
.equ DPJ,   -136
.equ BDEN,  -144
.equ BJ,    -152
.equ ZJ,    -160
.equ AJ,    -168
.equ FTVAL, -176

.equ Q0,        -184
.equ QM1,       -192
.equ QM2,       -200
.equ QP1,       -208
.equ QP2,       -216
.equ P1,        -224
.equ P2,        -232
.equ P3,        -240
.equ M1,        -248
.equ M2,        -256
.equ M3,        -264
.equ BETA1,     -272
.equ BETA2,     -280
.equ BETA3,     -288
.equ TAU5,      -296
.equ W1,        -304
.equ W2,        -312
.equ W3,        -320
.equ FCVAL,     -328
.equ SUMPTERM,  -336
.equ SUMMTERM,  -344
.equ QPLUS,     -352
.equ QMINUS,    -360

.equ RHOL,   -368
.equ UL,     -376
.equ VL,     -384
.equ WL,     -392
.equ PL,     -400
.equ GAML,   -408
.equ EPSL,   -416
.equ RHOR,   -424
.equ UR,     -432
.equ VR,     -440
.equ WR,     -448
.equ PR,     -456
.equ GAMR,   -464
.equ EPSR,   -472
.equ CL,     -480
.equ CR,     -488
.equ SL,     -496
.equ SR,     -504
.equ EL,     -512
.equ ER,     -520
.equ UL0,    -528
.equ UL1,    -536
.equ UL2,    -544
.equ UL3,    -552
.equ UL4,    -560
.equ UR0,    -568
.equ UR1,    -576
.equ UR2,    -584
.equ UR3,    -592
.equ UR4,    -600
.equ FL0,    -608
.equ FL1,    -616
.equ FL2,    -624
.equ FL3,    -632
.equ FL4,    -640
.equ FR0,    -648
.equ FR1,    -656
.equ FR2,    -664
.equ FR3,    -672
.equ FR4,    -680
.equ QSTAR,  -688
.equ PSTAR,  -696
.equ NL,     -704
.equ NR,     -712
.equ DL,     -720
.equ DR,     -728
.equ USTARL0,-736
.equ USTARL1,-744
.equ USTARL2,-752
.equ USTARL3,-760
.equ USTARL4,-768
.equ USTARR0,-776
.equ USTARR1,-784
.equ USTARR2,-792
.equ USTARR3,-800
.equ USTARR4,-808
.equ FOUT0,  -816
.equ FOUT1,  -824
.equ FOUT2,  -832
.equ FOUT3,  -840
.equ FOUT4,  -848
.equ RHOA,   -856
.equ UA,     -864
.equ VA,     -872
.equ WA,     -880
.equ EPSA,   -888
.equ RHOB,   -896
.equ UB,     -904
.equ VB,     -912
.equ WB,     -920
.equ EPSB,   -928
.equ NU,     -936
.equ EVA,    -944
.equ EVB,    -952
.equ WA0,    -960
.equ WA1,    -968
.equ WA2,    -976
.equ WA3,    -984
.equ WA4,    -992
.equ WB0,   -1000
.equ WB1,   -1008
.equ WB2,   -1016
.equ WB3,   -1024
.equ WB4,   -1032

.section .rodata
.align 8
LC_eta:     .double 1e-99
LC_085:     .double 0.85
LC_075:     .double 0.75
LC_010:     .double 0.10
LC_050:     .double 0.50
LC_one:     .double 1.0
LC_13_12:   .double 1.0833333333333333
LC_1_4:     .double 0.25
LC_eps36:   .double 1e-36
LC_1_3:     .double 0.3333333333333333
LC_7_6:     .double 1.1666666666666667
LC_11_6:    .double 1.8333333333333333
LC_1_6:     .double 0.16666666666666666
LC_5_6:     .double 0.8333333333333334
LC_05:      .double 0.5
LC_gp1:     .double 0.1
LC_gp2:     .double 0.6
LC_gp3:     .double 0.3
LC_gm1:     .double 0.3
LC_gm2:     .double 0.6
LC_gm3:     .double 0.1
LC_4:       .double 4.0
LC_3:       .double 3.0
.align 16
LC_absmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

.section .text
.globl spark_faceflux
.type spark_faceflux,@function
spark_faceflux:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rsp, %rbp
    sub $1040, %rsp

    mov %rdi, %r13
    mov %rsi, %r14
    mov %rdx, %r15
    mov %rcx, %rbx
    mov %r8,  %r12

    movsd %xmm0, TINY(%rbp)
    movsd %xmm1, SMALLDENS(%rbp)
    movsd %xmm2, SMALLPRES(%rbp)
    movsd %xmm3, CVISC(%rbp)

    mov %r13, %rax
    add $4, %rax
    shl $3, %rax
    sub %rax, %rsp
    mov %rsp, FT_BASE(%rbp)

    mov %r13, %rax
    add $2, %rax
    shl $3, %rax
    sub %rax, %rsp
    mov %rsp, FC_BASE(%rbp)

    mov %r13, %rax
    add $2, %rax
    imul $56, %rax
    sub %rax, %rsp
    mov %rsp, QP_BASE(%rbp)

    mov %r13, %rax
    add $2, %rax
    imul $56, %rax
    sub %rax, %rsp
    mov %rsp, QM_BASE(%rbp)

    /* ================= Step A: flattening f~_j, j=-2..n+1 ================= */
    mov $-2, %r8
.LstepA_loop:
    mov %r13, %rax
    add $1, %rax
    cmp %rax, %r8
    jg .LstepA_done

    mov %r8, %rax
    sub $2, %rax
    CELLPTR %rcx, %rax
    movsd 32(%rcx), %xmm0
    movsd %xmm0, PM2(%rbp)

    mov %r8, %rax
    sub $1, %rax
    CELLPTR %rcx, %rax
    movsd 32(%rcx), %xmm0
    movsd %xmm0, PM1(%rbp)
    movsd 8(%rcx), %xmm1
    movsd %xmm1, UM1(%rbp)

    CELLPTR %rcx, %r8
    movsd 32(%rcx), %xmm0
    movsd %xmm0, P0(%rbp)
    movsd 40(%rcx), %xmm1
    movsd %xmm1, GAM0(%rbp)

    mov %r8, %rax
    add $1, %rax
    CELLPTR %rcx, %rax
    movsd 32(%rcx), %xmm0
    movsd %xmm0, P1A(%rbp)
    movsd 8(%rcx), %xmm1
    movsd %xmm1, UP1(%rbp)

    mov %r8, %rax
    add $2, %rax
    CELLPTR %rcx, %rax
    movsd 32(%rcx), %xmm0
    movsd %xmm0, P2A(%rbp)

    movsd P1A(%rbp), %xmm0
    subsd PM1(%rbp), %xmm0
    andpd LC_absmask(%rip), %xmm0
    movsd %xmm0, DPJ(%rbp)

    movsd P2A(%rbp), %xmm0
    subsd PM2(%rbp), %xmm0
    andpd LC_absmask(%rip), %xmm0
    movsd LC_eta(%rip), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, BDEN(%rbp)

    movsd DPJ(%rbp), %xmm0
    divsd BDEN(%rbp), %xmm0
    movsd %xmm0, BJ(%rbp)

    movsd GAM0(%rbp), %xmm0
    mulsd P0(%rbp), %xmm0
    movsd DPJ(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, ZJ(%rbp)

    movsd LC_085(%rip), %xmm0
    subsd BJ(%rbp), %xmm0
    divsd LC_010(%rip), %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    movsd LC_one(%rip), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, AJ(%rbp)

    movsd UM1(%rbp), %xmm1
    movsd UP1(%rbp), %xmm0
    comisd %xmm1, %xmm0
    jae .LstepA_fullone

    movsd LC_075(%rip), %xmm0
    subsd ZJ(%rbp), %xmm0
    divsd LC_050(%rip), %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    movsd LC_one(%rip), %xmm1
    minsd %xmm1, %xmm0
    movsd AJ(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, FTVAL(%rbp)
    jmp .LstepA_store

.LstepA_fullone:
    movsd LC_one(%rip), %xmm0
    movsd %xmm0, FTVAL(%rbp)

.LstepA_store:
    mov %r8, %rax
    add $2, %rax
    shl $3, %rax
    mov FT_BASE(%rbp), %rcx
    add %rax, %rcx
    movsd FTVAL(%rbp), %xmm0
    movsd %xmm0, (%rcx)

    add $1, %r8
    jmp .LstepA_loop
.LstepA_done:

    /* ================= Step B: f_C = min of 3 neighbours, C=-1..n ================= */
    mov $-1, %r8
.LstepB_loop:
    cmp %r13, %r8
    jg .LstepB_done

    mov FT_BASE(%rbp), %rcx

    mov %r8, %rax
    add $1, %rax
    shl $3, %rax
    add %rcx, %rax
    movsd (%rax), %xmm0

    mov %r8, %rax
    add $2, %rax
    shl $3, %rax
    add %rcx, %rax
    movsd (%rax), %xmm1

    mov %r8, %rax
    add $3, %rax
    shl $3, %rax
    add %rcx, %rax
    movsd (%rax), %xmm2

    minsd %xmm1, %xmm0
    minsd %xmm2, %xmm0

    mov FC_BASE(%rbp), %rdx
    mov %r8, %rax
    add $1, %rax
    shl $3, %rax
    add %rax, %rdx
    movsd %xmm0, (%rdx)

    add $1, %r8
    jmp .LstepB_loop
.LstepB_done:

    /* ================= Step C: reconstruction, C=-1..n, v=0..6 ================= */
    mov $-1, %r8
.LstepC_Cloop:
    cmp %r13, %r8
    jg .LstepC_done

    mov FC_BASE(%rbp), %rcx
    mov %r8, %rax
    add $1, %rax
    shl $3, %rax
    add %rax, %rcx
    movsd (%rcx), %xmm0
    movsd %xmm0, FCVAL(%rbp)

    mov $0, %r9
.LstepC_vloop:
    cmp $7, %r9
    jge .LstepC_vdone

    mov %r8, %rax
    sub $2, %rax
    CELLPTR %rcx, %rax
    movsd (%rcx,%r9,8), %xmm0
    movsd %xmm0, QM2(%rbp)

    mov %r8, %rax
    sub $1, %rax
    CELLPTR %rcx, %rax
    movsd (%rcx,%r9,8), %xmm0
    movsd %xmm0, QM1(%rbp)

    CELLPTR %rcx, %r8
    movsd (%rcx,%r9,8), %xmm0
    movsd %xmm0, Q0(%rbp)

    mov %r8, %rax
    add $1, %rax
    CELLPTR %rcx, %rax
    movsd (%rcx,%r9,8), %xmm0
    movsd %xmm0, QP1(%rbp)

    mov %r8, %rax
    add $2, %rax
    CELLPTR %rcx, %rax
    movsd (%rcx,%r9,8), %xmm0
    movsd %xmm0, QP2(%rbp)

    movsd QM2(%rbp), %xmm0
    mulsd LC_1_3(%rip), %xmm0
    movsd QM1(%rbp), %xmm1
    mulsd LC_7_6(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd Q0(%rbp), %xmm1
    mulsd LC_11_6(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, P1(%rbp)

    movsd QM1(%rbp), %xmm0
    mulsd LC_1_6(%rip), %xmm0
    movsd Q0(%rbp), %xmm1
    mulsd LC_5_6(%rip), %xmm1
    movsd QP1(%rbp), %xmm2
    mulsd LC_1_3(%rip), %xmm2
    movsd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    subsd %xmm0, %xmm3
    movsd %xmm3, P2(%rbp)

    movsd Q0(%rbp), %xmm0
    mulsd LC_1_3(%rip), %xmm0
    movsd QP1(%rbp), %xmm1
    mulsd LC_5_6(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd QP2(%rbp), %xmm1
    mulsd LC_1_6(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, P3(%rbp)

    movsd QM2(%rbp), %xmm0
    mulsd LC_1_6(%rip), %xmm0
    movsd QM1(%rbp), %xmm1
    mulsd LC_5_6(%rip), %xmm1
    movsd Q0(%rbp), %xmm2
    mulsd LC_1_3(%rip), %xmm2
    movsd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    subsd %xmm0, %xmm3
    movsd %xmm3, M1(%rbp)

    movsd QM1(%rbp), %xmm0
    mulsd LC_1_3(%rip), %xmm0
    movsd Q0(%rbp), %xmm1
    mulsd LC_5_6(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd QP1(%rbp), %xmm1
    mulsd LC_1_6(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, M2(%rbp)

    movsd Q0(%rbp), %xmm0
    mulsd LC_11_6(%rip), %xmm0
    movsd QP1(%rbp), %xmm1
    mulsd LC_7_6(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd QP2(%rbp), %xmm1
    mulsd LC_1_3(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, M3(%rbp)

    movsd QM1(%rbp), %xmm0
    addsd %xmm0, %xmm0
    movsd QM2(%rbp), %xmm1
    subsd %xmm0, %xmm1
    addsd Q0(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    mulsd LC_13_12(%rip), %xmm1

    movsd QM1(%rbp), %xmm2
    mulsd LC_4(%rip), %xmm2
    movsd QM2(%rbp), %xmm3
    subsd %xmm2, %xmm3
    movsd Q0(%rbp), %xmm4
    mulsd LC_3(%rip), %xmm4
    addsd %xmm4, %xmm3
    mulsd %xmm3, %xmm3
    mulsd LC_1_4(%rip), %xmm3
    addsd %xmm3, %xmm1
    movsd %xmm1, BETA1(%rbp)

    movsd Q0(%rbp), %xmm0
    addsd %xmm0, %xmm0
    movsd QM1(%rbp), %xmm1
    subsd %xmm0, %xmm1
    addsd QP1(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    mulsd LC_13_12(%rip), %xmm1

    movsd QM1(%rbp), %xmm2
    subsd QP1(%rbp), %xmm2
    mulsd %xmm2, %xmm2
    mulsd LC_1_4(%rip), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, BETA2(%rbp)

    movsd QP1(%rbp), %xmm0
    addsd %xmm0, %xmm0
    movsd Q0(%rbp), %xmm1
    subsd %xmm0, %xmm1
    addsd QP2(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    mulsd LC_13_12(%rip), %xmm1

    movsd Q0(%rbp), %xmm2
    mulsd LC_3(%rip), %xmm2
    movsd QP1(%rbp), %xmm3
    mulsd LC_4(%rip), %xmm3
    subsd %xmm3, %xmm2
    addsd QP2(%rbp), %xmm2
    mulsd %xmm2, %xmm2
    mulsd LC_1_4(%rip), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, BETA3(%rbp)

    movsd BETA1(%rbp), %xmm0
    subsd BETA3(%rbp), %xmm0
    andpd LC_absmask(%rip), %xmm0
    movsd %xmm0, TAU5(%rbp)

    movsd BETA1(%rbp), %xmm0
    addsd LC_eps36(%rip), %xmm0
    movsd TAU5(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd LC_one(%rip), %xmm1
    movsd %xmm1, W1(%rbp)

    movsd BETA2(%rbp), %xmm0
    addsd LC_eps36(%rip), %xmm0
    movsd TAU5(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd LC_one(%rip), %xmm1
    movsd %xmm1, W2(%rbp)

    movsd BETA3(%rbp), %xmm0
    addsd LC_eps36(%rip), %xmm0
    movsd TAU5(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd LC_one(%rip), %xmm1
    movsd %xmm1, W3(%rbp)

    movsd W1(%rbp), %xmm0
    mulsd LC_gp1(%rip), %xmm0
    movsd W2(%rbp), %xmm1
    mulsd LC_gp2(%rip), %xmm1
    movsd W3(%rbp), %xmm2
    mulsd LC_gp3(%rip), %xmm2
    movsd %xmm0, %xmm3
    addsd %xmm1, %xmm3
    addsd %xmm2, %xmm3

    movsd %xmm0, %xmm4
    mulsd P1(%rbp), %xmm4
    movsd %xmm1, %xmm5
    mulsd P2(%rbp), %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm2, %xmm5
    mulsd P3(%rbp), %xmm5
    addsd %xmm5, %xmm4
    divsd %xmm3, %xmm4
    movsd %xmm4, SUMPTERM(%rbp)

    movsd W1(%rbp), %xmm0
    mulsd LC_gm1(%rip), %xmm0
    movsd W2(%rbp), %xmm1
    mulsd LC_gm2(%rip), %xmm1
    movsd W3(%rbp), %xmm2
    mulsd LC_gm3(%rip), %xmm2
    movsd %xmm0, %xmm3
    addsd %xmm1, %xmm3
    addsd %xmm2, %xmm3

    movsd %xmm0, %xmm4
    mulsd M1(%rbp), %xmm4
    movsd %xmm1, %xmm5
    mulsd M2(%rbp), %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm2, %xmm5
    mulsd M3(%rbp), %xmm5
    addsd %xmm5, %xmm4
    divsd %xmm3, %xmm4
    movsd %xmm4, SUMMTERM(%rbp)

    movsd FCVAL(%rbp), %xmm0
    movsd LC_one(%rip), %xmm1
    subsd %xmm0, %xmm1
    movsd Q0(%rbp), %xmm2

    movsd SUMPTERM(%rbp), %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm2, %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, QPLUS(%rbp)

    movsd SUMMTERM(%rbp), %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm2, %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, QMINUS(%rbp)

    movsd QPLUS(%rbp), %xmm0
    subsd Q0(%rbp), %xmm0
    movsd Q0(%rbp), %xmm1
    subsd QMINUS(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm0
    ja .LstepC_mono_ok
    movsd Q0(%rbp), %xmm3
    movsd %xmm3, QPLUS(%rbp)
    movsd %xmm3, QMINUS(%rbp)
.LstepC_mono_ok:

    mov %r8, %rax
    add $1, %rax
    imul $7, %rax
    add %r9, %rax
    shl $3, %rax
    mov QP_BASE(%rbp), %rcx
    add %rax, %rcx
    movsd QPLUS(%rbp), %xmm0
    movsd %xmm0, (%rcx)
    mov QM_BASE(%rbp), %rcx
    add %rax, %rcx
    movsd QMINUS(%rbp), %xmm0
    movsd %xmm0, (%rcx)

    add $1, %r9
    jmp .LstepC_vloop
.LstepC_vdone:
    add $1, %r8
    jmp .LstepC_Cloop
.LstepC_done:

    /* ================= Step D: face loop, f=0..n ================= */
    mov $0, %r8
.LstepD_loop:
    cmp %r13, %r8
    jg .LstepD_done

    mov QP_BASE(%rbp), %rax
    mov %r8, %rcx
    imul $56, %rcx
    add %rax, %rcx

    mov QM_BASE(%rbp), %rax
    mov %r8, %rdx
    add $1, %rdx
    imul $56, %rdx
    add %rax, %rdx

    movsd (%rcx), %xmm0
    maxsd SMALLDENS(%rbp), %xmm0
    movsd %xmm0, RHOL(%rbp)
    movsd 8(%rcx), %xmm0
    movsd %xmm0, UL(%rbp)
    movsd 16(%rcx), %xmm0
    movsd %xmm0, VL(%rbp)
    movsd 24(%rcx), %xmm0
    movsd %xmm0, WL(%rbp)
    movsd 32(%rcx), %xmm0
    maxsd SMALLPRES(%rbp), %xmm0
    movsd %xmm0, PL(%rbp)
    movsd 40(%rcx), %xmm0
    movsd %xmm0, GAML(%rbp)
    movsd 48(%rcx), %xmm0
    movsd %xmm0, EPSL(%rbp)

    movsd (%rdx), %xmm0
    maxsd SMALLDENS(%rbp), %xmm0
    movsd %xmm0, RHOR(%rbp)
    movsd 8(%rdx), %xmm0
    movsd %xmm0, UR(%rbp)
    movsd 16(%rdx), %xmm0
    movsd %xmm0, VR(%rbp)
    movsd 24(%rdx), %xmm0
    movsd %xmm0, WR(%rbp)
    movsd 32(%rdx), %xmm0
    maxsd SMALLPRES(%rbp), %xmm0
    movsd %xmm0, PR(%rbp)
    movsd 40(%rdx), %xmm0
    movsd %xmm0, GAMR(%rbp)
    movsd 48(%rdx), %xmm0
    movsd %xmm0, EPSR(%rbp)

    mov %r8, %rax
    shl $3, %rax
    add %r15, %rax
    mov (%rax), %r9

    mov %r8, %rax
    add $1, %rax
    shl $3, %rax
    add %r15, %rax
    mov (%rax), %r10

    or %r10, %r9

    mov $0, %r10
    movsd TINY(%rbp), %xmm1
    movsd RHOL(%rbp), %xmm0
    comisd %xmm1, %xmm0
    jae .Lzf1
    mov $1, %r10
.Lzf1:
    movsd PL(%rbp), %xmm0
    comisd %xmm1, %xmm0
    jae .Lzf2
    mov $1, %r10
.Lzf2:
    movsd RHOR(%rbp), %xmm0
    comisd %xmm1, %xmm0
    jae .Lzf3
    mov $1, %r10
.Lzf3:
    movsd PR(%rbp), %xmm0
    comisd %xmm1, %xmm0
    jae .Lzf4
    mov $1, %r10
.Lzf4:

    test %r10, %r10
    jnz .Lface_zero

    movsd GAML(%rbp), %xmm0
    mulsd PL(%rbp), %xmm0
    divsd RHOL(%rbp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, CL(%rbp)

    movsd GAMR(%rbp), %xmm0
    mulsd PR(%rbp), %xmm0
    divsd RHOR(%rbp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, CR(%rbp)

    movsd UL(%rbp), %xmm0
    subsd CL(%rbp), %xmm0
    movsd UR(%rbp), %xmm1
    subsd CR(%rbp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, SL(%rbp)

    movsd UL(%rbp), %xmm0
    addsd CL(%rbp), %xmm0
    movsd UR(%rbp), %xmm1
    addsd CR(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, SR(%rbp)

    movsd UL(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd VL(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd WL(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd RHOL(%rbp), %xmm0
    mulsd LC_05(%rip), %xmm0
    addsd EPSL(%rbp), %xmm0
    movsd %xmm0, EL(%rbp)

    movsd UR(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd VR(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd WR(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd RHOR(%rbp), %xmm0
    mulsd LC_05(%rip), %xmm0
    addsd EPSR(%rbp), %xmm0
    movsd %xmm0, ER(%rbp)

    movsd RHOL(%rbp), %xmm0
    movsd %xmm0, UL0(%rbp)
    movsd RHOL(%rbp), %xmm0
    mulsd UL(%rbp), %xmm0
    movsd %xmm0, UL1(%rbp)
    movsd RHOL(%rbp), %xmm0
    mulsd VL(%rbp), %xmm0
    movsd %xmm0, UL2(%rbp)
    movsd RHOL(%rbp), %xmm0
    mulsd WL(%rbp), %xmm0
    movsd %xmm0, UL3(%rbp)
    movsd EL(%rbp), %xmm0
    movsd %xmm0, UL4(%rbp)

    movsd RHOR(%rbp), %xmm0
    movsd %xmm0, UR0(%rbp)
    movsd RHOR(%rbp), %xmm0
    mulsd UR(%rbp), %xmm0
    movsd %xmm0, UR1(%rbp)
    movsd RHOR(%rbp), %xmm0
    mulsd VR(%rbp), %xmm0
    movsd %xmm0, UR2(%rbp)
    movsd RHOR(%rbp), %xmm0
    mulsd WR(%rbp), %xmm0
    movsd %xmm0, UR3(%rbp)
    movsd ER(%rbp), %xmm0
    movsd %xmm0, UR4(%rbp)

    movsd UL1(%rbp), %xmm0
    movsd %xmm0, FL0(%rbp)
    movsd UL1(%rbp), %xmm0
    mulsd UL(%rbp), %xmm0
    addsd PL(%rbp), %xmm0
    movsd %xmm0, FL1(%rbp)
    movsd UL1(%rbp), %xmm0
    mulsd VL(%rbp), %xmm0
    movsd %xmm0, FL2(%rbp)
    movsd UL1(%rbp), %xmm0
    mulsd WL(%rbp), %xmm0
    movsd %xmm0, FL3(%rbp)
    movsd EL(%rbp), %xmm0
    addsd PL(%rbp), %xmm0
    mulsd UL(%rbp), %xmm0
    movsd %xmm0, FL4(%rbp)

    movsd UR1(%rbp), %xmm0
    movsd %xmm0, FR0(%rbp)
    movsd UR1(%rbp), %xmm0
    mulsd UR(%rbp), %xmm0
    addsd PR(%rbp), %xmm0
    movsd %xmm0, FR1(%rbp)
    movsd UR1(%rbp), %xmm0
    mulsd VR(%rbp), %xmm0
    movsd %xmm0, FR2(%rbp)
    movsd UR1(%rbp), %xmm0
    mulsd WR(%rbp), %xmm0
    movsd %xmm0, FR3(%rbp)
    movsd ER(%rbp), %xmm0
    addsd PR(%rbp), %xmm0
    mulsd UR(%rbp), %xmm0
    movsd %xmm0, FR4(%rbp)

    movsd SR(%rbp), %xmm0
    subsd UR(%rbp), %xmm0
    movsd %xmm0, %xmm1
    mulsd RHOR(%rbp), %xmm1
    mulsd UR(%rbp), %xmm1

    movsd SL(%rbp), %xmm2
    subsd UL(%rbp), %xmm2
    movsd %xmm2, %xmm3
    mulsd RHOL(%rbp), %xmm3
    mulsd UL(%rbp), %xmm3

    subsd %xmm3, %xmm1
    addsd PL(%rbp), %xmm1
    subsd PR(%rbp), %xmm1

    movsd %xmm0, %xmm4
    mulsd RHOR(%rbp), %xmm4
    movsd %xmm2, %xmm5
    mulsd RHOL(%rbp), %xmm5
    subsd %xmm5, %xmm4

    divsd %xmm4, %xmm1
    movsd %xmm1, QSTAR(%rbp)

    movsd SL(%rbp), %xmm0
    subsd UL(%rbp), %xmm0
    movsd %xmm0, NL(%rbp)
    movsd SR(%rbp), %xmm0
    subsd UR(%rbp), %xmm0
    movsd %xmm0, NR(%rbp)

    movsd SL(%rbp), %xmm0
    subsd QSTAR(%rbp), %xmm0
    movsd %xmm0, DL(%rbp)
    movsd SR(%rbp), %xmm0
    subsd QSTAR(%rbp), %xmm0
    movsd %xmm0, DR(%rbp)

    movsd QSTAR(%rbp), %xmm0
    subsd UL(%rbp), %xmm0
    mulsd RHOL(%rbp), %xmm0
    mulsd NL(%rbp), %xmm0
    addsd PL(%rbp), %xmm0
    movsd %xmm0, PSTAR(%rbp)

    movsd RHOL(%rbp), %xmm0
    mulsd NL(%rbp), %xmm0
    divsd DL(%rbp), %xmm0
    movsd %xmm0, USTARL0(%rbp)
    movsd %xmm0, %xmm1
    mulsd QSTAR(%rbp), %xmm1
    movsd %xmm1, USTARL1(%rbp)
    movsd RHOL(%rbp), %xmm1
    mulsd VL(%rbp), %xmm1
    mulsd NL(%rbp), %xmm1
    divsd DL(%rbp), %xmm1
    movsd %xmm1, USTARL2(%rbp)
    movsd RHOL(%rbp), %xmm1
    mulsd WL(%rbp), %xmm1
    mulsd NL(%rbp), %xmm1
    divsd DL(%rbp), %xmm1
    movsd %xmm1, USTARL3(%rbp)
    movsd EL(%rbp), %xmm1
    mulsd NL(%rbp), %xmm1
    movsd PSTAR(%rbp), %xmm2
    mulsd QSTAR(%rbp), %xmm2
    addsd %xmm2, %xmm1
    movsd PL(%rbp), %xmm2
    mulsd UL(%rbp), %xmm2
    subsd %xmm2, %xmm1
    divsd DL(%rbp), %xmm1
    movsd %xmm1, USTARL4(%rbp)

    movsd RHOR(%rbp), %xmm0
    mulsd NR(%rbp), %xmm0
    divsd DR(%rbp), %xmm0
    movsd %xmm0, USTARR0(%rbp)
    movsd %xmm0, %xmm1
    mulsd QSTAR(%rbp), %xmm1
    movsd %xmm1, USTARR1(%rbp)
    movsd RHOR(%rbp), %xmm1
    mulsd VR(%rbp), %xmm1
    mulsd NR(%rbp), %xmm1
    divsd DR(%rbp), %xmm1
    movsd %xmm1, USTARR2(%rbp)
    movsd RHOR(%rbp), %xmm1
    mulsd WR(%rbp), %xmm1
    mulsd NR(%rbp), %xmm1
    divsd DR(%rbp), %xmm1
    movsd %xmm1, USTARR3(%rbp)
    movsd ER(%rbp), %xmm1
    mulsd NR(%rbp), %xmm1
    movsd PSTAR(%rbp), %xmm2
    mulsd QSTAR(%rbp), %xmm2
    addsd %xmm2, %xmm1
    movsd PR(%rbp), %xmm2
    mulsd UR(%rbp), %xmm2
    subsd %xmm2, %xmm1
    divsd DR(%rbp), %xmm1
    movsd %xmm1, USTARR4(%rbp)

    test %rbx, %rbx
    jz .Lface_normalsolve
    test %r9, %r9
    jz .Lface_normalsolve
    jmp .Lface_hybridsolve

.Lface_normalsolve:
    xorpd %xmm10, %xmm10
    movsd SL(%rbp), %xmm0
    comisd %xmm10, %xmm0
    jb .Lface_SLneg

    movsd FL0(%rbp), %xmm1
    movsd %xmm1, FOUT0(%rbp)
    movsd FL1(%rbp), %xmm1
    movsd %xmm1, FOUT1(%rbp)
    movsd FL2(%rbp), %xmm1
    movsd %xmm1, FOUT2(%rbp)
    movsd FL3(%rbp), %xmm1
    movsd %xmm1, FOUT3(%rbp)
    movsd FL4(%rbp), %xmm1
    movsd %xmm1, FOUT4(%rbp)
    jmp .Lface_visc

.Lface_SLneg:
    movsd QSTAR(%rbp), %xmm0
    comisd %xmm10, %xmm0
    jb .Lface_qneg

    movsd SL(%rbp), %xmm1
    movsd USTARL0(%rbp), %xmm2
    subsd UL0(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd FL0(%rbp), %xmm2
    movsd %xmm2, FOUT0(%rbp)

    movsd USTARL1(%rbp), %xmm2
    subsd UL1(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd FL1(%rbp), %xmm2
    movsd %xmm2, FOUT1(%rbp)

    movsd USTARL2(%rbp), %xmm2
    subsd UL2(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd FL2(%rbp), %xmm2
    movsd %xmm2, FOUT2(%rbp)

    movsd USTARL3(%rbp), %xmm2
    subsd UL3(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd FL3(%rbp), %xmm2
    movsd %xmm2, FOUT3(%rbp)

    movsd USTARL4(%rbp), %xmm2
    subsd UL4(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd FL4(%rbp), %xmm2
    movsd %xmm2, FOUT4(%rbp)
    jmp .Lface_visc

.Lface_qneg:
    movsd SR(%rbp), %xmm0
    comisd %xmm10, %xmm0
    jb .Lface_SRneg

    movsd SR(%rbp), %xmm1
    movsd USTARR0(%rbp), %xmm2
    subsd UR0(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd FR0(%rbp), %xmm2
    movsd %xmm2, FOUT0(%rbp)

    movsd USTARR1(%rbp), %xmm2
    subsd UR1(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd FR1(%rbp), %xmm2
    movsd %xmm2, FOUT1(%rbp)

    movsd USTARR2(%rbp), %xmm2
    subsd UR2(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd FR2(%rbp), %xmm2
    movsd %xmm2, FOUT2(%rbp)

    movsd USTARR3(%rbp), %xmm2
    subsd UR3(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd FR3(%rbp), %xmm2
    movsd %xmm2, FOUT3(%rbp)

    movsd USTARR4(%rbp), %xmm2
    subsd UR4(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd FR4(%rbp), %xmm2
    movsd %xmm2, FOUT4(%rbp)
    jmp .Lface_visc

.Lface_SRneg:
    movsd FR0(%rbp), %xmm1
    movsd %xmm1, FOUT0(%rbp)
    movsd FR1(%rbp), %xmm1
    movsd %xmm1, FOUT1(%rbp)
    movsd FR2(%rbp), %xmm1
    movsd %xmm1, FOUT2(%rbp)
    movsd FR3(%rbp), %xmm1
    movsd %xmm1, FOUT3(%rbp)
    movsd FR4(%rbp), %xmm1
    movsd %xmm1, FOUT4(%rbp)
    jmp .Lface_visc

.Lface_hybridsolve:
    xorpd %xmm10, %xmm10
    movsd SL(%rbp), %xmm0
    comisd %xmm10, %xmm0
    ja .Lface_hyb_SLpos

    movsd SR(%rbp), %xmm0
    comisd %xmm10, %xmm0
    jb .Lface_hyb_SRneg

    movsd SR(%rbp), %xmm1
    movsd SL(%rbp), %xmm2
    movsd %xmm1, %xmm3
    subsd %xmm2, %xmm3

    movsd %xmm1, %xmm4
    mulsd FL0(%rbp), %xmm4
    movsd %xmm2, %xmm5
    mulsd FR0(%rbp), %xmm5
    subsd %xmm5, %xmm4
    movsd %xmm1, %xmm5
    mulsd %xmm2, %xmm5
    movsd UR0(%rbp), %xmm6
    subsd UL0(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    divsd %xmm3, %xmm4
    movsd %xmm4, FOUT0(%rbp)

    movsd %xmm1, %xmm4
    mulsd FL1(%rbp), %xmm4
    movsd %xmm2, %xmm5
    mulsd FR1(%rbp), %xmm5
    subsd %xmm5, %xmm4
    movsd %xmm1, %xmm5
    mulsd %xmm2, %xmm5
    movsd UR1(%rbp), %xmm6
    subsd UL1(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    divsd %xmm3, %xmm4
    movsd %xmm4, FOUT1(%rbp)

    movsd %xmm1, %xmm4
    mulsd FL2(%rbp), %xmm4
    movsd %xmm2, %xmm5
    mulsd FR2(%rbp), %xmm5
    subsd %xmm5, %xmm4
    movsd %xmm1, %xmm5
    mulsd %xmm2, %xmm5
    movsd UR2(%rbp), %xmm6
    subsd UL2(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    divsd %xmm3, %xmm4
    movsd %xmm4, FOUT2(%rbp)

    movsd %xmm1, %xmm4
    mulsd FL3(%rbp), %xmm4
    movsd %xmm2, %xmm5
    mulsd FR3(%rbp), %xmm5
    subsd %xmm5, %xmm4
    movsd %xmm1, %xmm5
    mulsd %xmm2, %xmm5
    movsd UR3(%rbp), %xmm6
    subsd UL3(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    divsd %xmm3, %xmm4
    movsd %xmm4, FOUT3(%rbp)

    movsd %xmm1, %xmm4
    mulsd FL4(%rbp), %xmm4
    movsd %xmm2, %xmm5
    mulsd FR4(%rbp), %xmm5
    subsd %xmm5, %xmm4
    movsd %xmm1, %xmm5
    mulsd %xmm2, %xmm5
    movsd UR4(%rbp), %xmm6
    subsd UL4(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    divsd %xmm3, %xmm4
    movsd %xmm4, FOUT4(%rbp)
    jmp .Lface_visc

.Lface_hyb_SLpos:
    movsd FL0(%rbp), %xmm1
    movsd %xmm1, FOUT0(%rbp)
    movsd FL1(%rbp), %xmm1
    movsd %xmm1, FOUT1(%rbp)
    movsd FL2(%rbp), %xmm1
    movsd %xmm1, FOUT2(%rbp)
    movsd FL3(%rbp), %xmm1
    movsd %xmm1, FOUT3(%rbp)
    movsd FL4(%rbp), %xmm1
    movsd %xmm1, FOUT4(%rbp)
    jmp .Lface_visc

.Lface_hyb_SRneg:
    movsd FR0(%rbp), %xmm1
    movsd %xmm1, FOUT0(%rbp)
    movsd FR1(%rbp), %xmm1
    movsd %xmm1, FOUT1(%rbp)
    movsd FR2(%rbp), %xmm1
    movsd %xmm1, FOUT2(%rbp)
    movsd FR3(%rbp), %xmm1
    movsd %xmm1, FOUT3(%rbp)
    movsd FR4(%rbp), %xmm1
    movsd %xmm1, FOUT4(%rbp)
    jmp .Lface_visc

.Lface_zero:
    xorpd %xmm0, %xmm0
    movsd %xmm0, FOUT0(%rbp)
    movsd %xmm0, FOUT1(%rbp)
    movsd %xmm0, FOUT2(%rbp)
    movsd %xmm0, FOUT3(%rbp)
    movsd %xmm0, FOUT4(%rbp)

.Lface_visc:
    mov %r8, %rax
    sub $1, %rax
    CELLPTR %rcx, %rax
    movsd (%rcx), %xmm0
    movsd %xmm0, RHOA(%rbp)
    movsd 8(%rcx), %xmm0
    movsd %xmm0, UA(%rbp)
    movsd 16(%rcx), %xmm0
    movsd %xmm0, VA(%rbp)
    movsd 24(%rcx), %xmm0
    movsd %xmm0, WA(%rbp)
    movsd 48(%rcx), %xmm0
    movsd %xmm0, EPSA(%rbp)

    CELLPTR %rcx, %r8
    movsd (%rcx), %xmm0
    movsd %xmm0, RHOB(%rbp)
    movsd 8(%rcx), %xmm0
    movsd %xmm0, UB(%rbp)
    movsd 16(%rcx), %xmm0
    movsd %xmm0, VB(%rbp)
    movsd 24(%rcx), %xmm0
    movsd %xmm0, WB(%rbp)
    movsd 48(%rcx), %xmm0
    movsd %xmm0, EPSB(%rbp)

    movsd UA(%rbp), %xmm0
    subsd UB(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    mulsd CVISC(%rbp), %xmm0
    movsd %xmm0, NU(%rbp)

    movsd UA(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd VA(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd WA(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd RHOA(%rbp), %xmm0
    mulsd LC_05(%rip), %xmm0
    addsd EPSA(%rbp), %xmm0
    movsd %xmm0, EVA(%rbp)

    movsd UB(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd VB(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd WB(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd RHOB(%rbp), %xmm0
    mulsd LC_05(%rip), %xmm0
    addsd EPSB(%rbp), %xmm0
    movsd %xmm0, EVB(%rbp)

    movsd RHOA(%rbp), %xmm0
    movsd %xmm0, WA0(%rbp)
    movsd RHOA(%rbp), %xmm0
    mulsd UA(%rbp), %xmm0
    movsd %xmm0, WA1(%rbp)
    movsd RHOA(%rbp), %xmm0
    mulsd VA(%rbp), %xmm0
    movsd %xmm0, WA2(%rbp)
    movsd RHOA(%rbp), %xmm0
    mulsd WA(%rbp), %xmm0
    movsd %xmm0, WA3(%rbp)
    movsd EVA(%rbp), %xmm0
    movsd %xmm0, WA4(%rbp)

    movsd RHOB(%rbp), %xmm0
    movsd %xmm0, WB0(%rbp)
    movsd RHOB(%rbp), %xmm0
    mulsd UB(%rbp), %xmm0
    movsd %xmm0, WB1(%rbp)
    movsd RHOB(%rbp), %xmm0
    mulsd VB(%rbp), %xmm0
    movsd %xmm0, WB2(%rbp)
    movsd RHOB(%rbp), %xmm0
    mulsd WB(%rbp), %xmm0
    movsd %xmm0, WB3(%rbp)
    movsd EVB(%rbp), %xmm0
    movsd %xmm0, WB4(%rbp)

    movsd WA0(%rbp), %xmm0
    subsd WB0(%rbp), %xmm0
    mulsd NU(%rbp), %xmm0
    addsd FOUT0(%rbp), %xmm0
    movsd %xmm0, FOUT0(%rbp)

    movsd WA1(%rbp), %xmm0
    subsd WB1(%rbp), %xmm0
    mulsd NU(%rbp), %xmm0
    addsd FOUT1(%rbp), %xmm0
    movsd %xmm0, FOUT1(%rbp)

    movsd WA2(%rbp), %xmm0
    subsd WB2(%rbp), %xmm0
    mulsd NU(%rbp), %xmm0
    addsd FOUT2(%rbp), %xmm0
    movsd %xmm0, FOUT2(%rbp)

    movsd WA3(%rbp), %xmm0
    subsd WB3(%rbp), %xmm0
    mulsd NU(%rbp), %xmm0
    addsd FOUT3(%rbp), %xmm0
    movsd %xmm0, FOUT3(%rbp)

    movsd WA4(%rbp), %xmm0
    subsd WB4(%rbp), %xmm0
    mulsd NU(%rbp), %xmm0
    addsd FOUT4(%rbp), %xmm0
    movsd %xmm0, FOUT4(%rbp)

    mov %r8, %rax
    imul $5, %rax
    shl $3, %rax
    add %r12, %rax
    movsd FOUT0(%rbp), %xmm0
    movsd %xmm0, (%rax)
    movsd FOUT1(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd FOUT2(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd FOUT3(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd FOUT4(%rbp), %xmm0
    movsd %xmm0, 32(%rax)

    add $1, %r8
    jmp .LstepD_loop
.LstepD_done:

    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size spark_faceflux, .-spark_faceflux
