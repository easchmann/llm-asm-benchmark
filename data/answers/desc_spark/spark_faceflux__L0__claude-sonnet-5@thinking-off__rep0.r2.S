/* spark_faceflux: x86-64 SysV, AT&T syntax, GAS */
.text
.globl spark_faceflux
.type spark_faceflux,@function

.equ Q_DENS, 0
.equ Q_VELX, 8
.equ Q_VELY, 16
.equ Q_VELZ, 24
.equ Q_PRES, 32
.equ Q_GAMC, 40
.equ Q_RHOE, 48
.equ QSZ, 56

/* Stack layout (locals), frame size must be large enough and 16-aligned */
.equ FR_SIZE, 1600

/* local offsets from rbp (all negative) */
.equ L_N,        -8
.equ L_Q,        -16
.equ L_SHOCK,    -24
.equ L_HYBRID,   -32
.equ L_FLUX,     -40
.equ L_TINY,     -48
.equ L_SMALLDENS,-56
.equ L_SMALLPRES,-64
.equ L_CVISC,    -72
.equ L_C,        -80
.equ L_FLAT,     -88

.equ L_S0, -200
.equ L_S1, -208
.equ L_S2, -216
.equ L_S3, -224
.equ L_S4, -232
.equ L_B1, -240
.equ L_B2, -248
.equ L_B3, -256
.equ L_A1, -264
.equ L_A2, -272
.equ L_A3, -280
.equ L_INV,-288
.equ L_UP, -296
.equ L_UM, -304

.equ L_QP, -400   /* 7 doubles: -400..-345 */
.equ L_QM, -480   /* 7 doubles: -480..-425 */
.equ L_PREVP, -160 /* 7 doubles: -160..-105 */

.equ L_A_PTR, -488
.equ L_B_PTR, -496
.equ L_F_PTR, -504
.equ L_HLLFLAG, -512

.equ L_rL,-520
.equ L_uL,-528
.equ L_vL,-536
.equ L_wL,-544
.equ L_pL,-552
.equ L_gL,-560
.equ L_eL,-568
.equ L_rR,-576
.equ L_uR,-584
.equ L_vR,-592
.equ L_wR,-600
.equ L_pR,-608
.equ L_gR,-616
.equ L_eR,-624
.equ L_cL,-632
.equ L_cR,-640
.equ L_SL,-648
.equ L_SR,-656
.equ L_u2L,-664
.equ L_u2R,-672
.equ L_UL0,-680
.equ L_UL1,-688
.equ L_UL2,-696
.equ L_UL3,-704
.equ L_UL4,-712
.equ L_UR0,-720
.equ L_UR1,-728
.equ L_UR2,-736
.equ L_UR3,-744
.equ L_UR4,-752
.equ L_FL0,-760
.equ L_FL1,-768
.equ L_FL2,-776
.equ L_FL3,-784
.equ L_FL4,-792
.equ L_FR0,-800
.equ L_FR1,-808
.equ L_FR2,-816
.equ L_FR3,-824
.equ L_FR4,-832
.equ L_T1,-840
.equ L_T2,-848
.equ L_qs,-856
.equ L_nL,-864
.equ L_dL,-872
.equ L_nR,-880
.equ L_dR,-888
.equ L_ps,-896
.equ L_S,-904
.equ L_US0,-912
.equ L_US1,-920
.equ L_US2,-928
.equ L_US3,-936
.equ L_US4,-944
.equ L_ea,-952
.equ L_eb,-960

/* extra temps for flattening loop (use high area, not overlapping above during riemann - flattening happens before riemann each iter, fine to reuse) */
.equ L_II,  -968
.equ L_QBASE, -976
.equ L_QC_ADDR, -984

spark_faceflux:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $FR_SIZE, %rsp

    movq    %rdi, L_N(%rbp)
    movq    %rsi, L_Q(%rbp)
    movq    %rdx, L_SHOCK(%rbp)
    movq    %rcx, L_HYBRID(%rbp)
    movq    %r8,  L_FLUX(%rbp)
    movsd   %xmm0, L_TINY(%rbp)
    movsd   %xmm1, L_SMALLDENS(%rbp)
    movsd   %xmm2, L_SMALLPRES(%rbp)
    movsd   %xmm3, L_CVISC(%rbp)

    movq    $-1, L_C(%rbp)

faceflux_loop:
    movq    L_C(%rbp), %rax
    cmpq    L_N(%rbp), %rax
    jg      faceflux_done

    /* ---- compute flattening(q, c) ---- */
    movq    L_C(%rbp), %rax          /* c */
    movq    %rax, L_QC_ADDR(%rbp)    /* reuse as c storage */
    movsd   .Lone(%rip), %xmm15      /* m = 1.0 */
    movq    %rax, %rcx
    decq    %rcx
    movq    %rcx, L_II(%rbp)         /* ii = c-1 */
flat_loop:
    movq    L_II(%rbp), %rcx
    movq    L_QC_ADDR(%rbp), %rax    /* c */
    cmpq    %rax, %rcx
    jg      flat_loop_end

    movq    L_Q(%rbp), %rdx          /* q */
    leaq    4(%rcx), %rax
    imulq   $56, %rax, %rax
    addq    %rdx, %rax               /* rax = &Q(ii,0) */
    movq    %rax, L_QBASE(%rbp)

    movsd   56+Q_PRES(%rax), %xmm0
    movsd   -56+Q_PRES(%rax), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, %xmm2   /* dp */

    movsd   112+Q_PRES(%rax), %xmm0
    movsd   -112+Q_PRES(%rax), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, %xmm3   /* dp2 */

    movsd   %xmm2, %xmm4
    andpd   .Labsmask(%rip), %xmm4
    movsd   %xmm3, %xmm5
    andpd   .Labsmask(%rip), %xmm5

    movsd   .Leps99(%rip), %xmm6
    maxsd   %xmm5, %xmm6
    movsd   %xmm4, %xmm7
    divsd   %xmm6, %xmm7   /* beta */

    movq    L_QBASE(%rbp), %rax
    movsd   Q_GAMC(%rax), %xmm8
    movsd   Q_PRES(%rax), %xmm9
    mulsd   %xmm9, %xmm8
    movsd   %xmm4, %xmm9
    divsd   %xmm8, %xmm9   /* z */

    movsd   .Lc085(%rip), %xmm10
    subsd   %xmm7, %xmm10
    divsd   .Lc010(%rip), %xmm10  /* f */
    movsd   .Lone(%rip), %xmm11
    minsd   %xmm11, %xmm10
    xorpd   %xmm11, %xmm11
    maxsd   %xmm11, %xmm10

    movq    L_QBASE(%rbp), %rax
    movsd   56+Q_VELX(%rax), %xmm12
    movsd   -56+Q_VELX(%rax), %xmm13
    comisd  %xmm13, %xmm12
    jae     flat_else
    movsd   .Lc075(%rip), %xmm14
    subsd   %xmm9, %xmm14
    divsd   .Lc050(%rip), %xmm14
    movsd   .Lone(%rip), %xmm11
    minsd   %xmm11, %xmm14
    maxsd   %xmm14, %xmm10
    jmp     flat_endif
flat_else:
    movsd   .Lone(%rip), %xmm10
flat_endif:
    minsd   %xmm10, %xmm15

    incq    L_II(%rbp)
    jmp     flat_loop
flat_loop_end:
    movsd   %xmm15, L_FLAT(%rbp)   /* flattening result */

    /* ---- reconstruct ---- */
    movq    L_Q(%rbp), %rdx
    movq    L_QC_ADDR(%rbp), %rax    /* c */
    leaq    4(%rax), %rax
    imulq   $56, %rax, %rax
    addq    %rdx, %rax
    movq    %rax, L_QBASE(%rbp)      /* &Q(c,0) base */

    xorq    %r15, %r15          /* v = 0 */
recon_vloop:
    cmpq    $7, %r15
    jge     recon_done

    movq    %r15, %rax
    imulq   $8, %rax, %rax
    movq    L_QBASE(%rbp), %rbx
    movsd   -112(%rbx,%rax), %xmm0   /* s0 */
    movsd   -56(%rbx,%rax), %xmm1    /* s1 */
    movsd   (%rbx,%rax), %xmm2       /* s2 */
    movsd   56(%rbx,%rax), %xmm3     /* s3 */
    movsd   112(%rbx,%rax), %xmm4    /* s4 */

    movsd   %xmm0, L_S0(%rbp)
    movsd   %xmm1, L_S1(%rbp)
    movsd   %xmm2, L_S2(%rbp)
    movsd   %xmm3, L_S3(%rbp)
    movsd   %xmm4, L_S4(%rbp)

    /* t = s0 - 2*s1 + s2 */
    movsd   %xmm0, %xmm5
    movsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm2, %xmm5     /* t */
    /* u = s0 - 4*s1 + 3*s2 */
    movsd   %xmm1, %xmm6
    mulsd   .Lc4(%rip), %xmm6
    movsd   %xmm0, %xmm7
    subsd   %xmm6, %xmm7
    movsd   %xmm2, %xmm6
    mulsd   .Lc3(%rip), %xmm6
    addsd   %xmm6, %xmm7    /* u */
    mulsd   %xmm5, %xmm5
    mulsd   .L13_12(%rip), %xmm5
    mulsd   %xmm7, %xmm7
    mulsd   .Lc025(%rip), %xmm7
    addsd   %xmm7, %xmm5
    movsd   %xmm5, %xmm8    /* b1 */

    movsd   %xmm1, %xmm5
    movsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm5
    movsd   %xmm1, %xmm6
    subsd   %xmm3, %xmm6
    mulsd   %xmm5, %xmm5
    mulsd   .L13_12(%rip), %xmm5
    mulsd   %xmm6, %xmm6
    mulsd   .Lc025(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, %xmm9    /* b2 */

    movsd   %xmm2, %xmm5
    movsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm2, %xmm6
    mulsd   .Lc3(%rip), %xmm6
    movsd   %xmm3, %xmm7
    mulsd   .Lc4(%rip), %xmm7
    subsd   %xmm7, %xmm6
    addsd   %xmm4, %xmm6
    mulsd   %xmm5, %xmm5
    mulsd   .L13_12(%rip), %xmm5
    mulsd   %xmm6, %xmm6
    mulsd   .Lc025(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, %xmm10   /* b3 */

    movsd   %xmm8, %xmm11
    subsd   %xmm10, %xmm11
    andpd   .Labsmask(%rip), %xmm11  /* tau */

    movsd   %xmm8, %xmm12
    addsd   .Lc1e_36(%rip), %xmm12
    movsd   %xmm11, %xmm13
    divsd   %xmm12, %xmm13
    addsd   .Lone(%rip), %xmm13
    movsd   %xmm13, %xmm8   /* b1 final */

    movsd   %xmm9, %xmm12
    addsd   .Lc1e_36(%rip), %xmm12
    movsd   %xmm11, %xmm13
    divsd   %xmm12, %xmm13
    addsd   .Lone(%rip), %xmm13
    movsd   %xmm13, %xmm9   /* b2 final */

    movsd   %xmm10, %xmm12
    addsd   .Lc1e_36(%rip), %xmm12
    movsd   %xmm11, %xmm13
    divsd   %xmm12, %xmm13
    addsd   .Lone(%rip), %xmm13
    movsd   %xmm13, %xmm10  /* b3 final */

    movsd   %xmm8, L_B1(%rbp)
    movsd   %xmm9, L_B2(%rbp)
    movsd   %xmm10, L_B3(%rbp)

    /* ---- up computation ---- */
    movsd   L_B1(%rbp), %xmm11
    mulsd   .Lc0_1(%rip), %xmm11   /* a1 = 0.1*b1 */
    movsd   L_B2(%rbp), %xmm12
    mulsd   .Lc0_6(%rip), %xmm12   /* a2 = 0.6*b2 */
    movsd   L_B3(%rbp), %xmm13
    mulsd   .Lc0_3(%rip), %xmm13   /* a3 = 0.3*b3 */
    movsd   %xmm11, L_A1(%rbp)
    movsd   %xmm12, L_A2(%rbp)
    movsd   %xmm13, L_A3(%rbp)
    movsd   %xmm11, %xmm14
    addsd   %xmm12, %xmm14
    addsd   %xmm13, %xmm14
    movsd   .Lone(%rip), %xmm0
    divsd   %xmm14, %xmm0
    movsd   %xmm0, L_INV(%rbp)

    movsd   L_S0(%rbp), %xmm1
    mulsd   .Lc2_6(%rip), %xmm1
    movsd   L_S1(%rbp), %xmm2
    mulsd   .Lcm7_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   L_S2(%rbp), %xmm2
    mulsd   .Lc11_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   L_INV(%rbp), %xmm1
    mulsd   L_A1(%rbp), %xmm1
    movsd   %xmm1, %xmm3

    movsd   L_S1(%rbp), %xmm1
    mulsd   .Lcm1_6(%rip), %xmm1
    movsd   L_S2(%rbp), %xmm2
    mulsd   .Lc5_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   L_S3(%rbp), %xmm2
    mulsd   .Lc2_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   L_INV(%rbp), %xmm1
    mulsd   L_A2(%rbp), %xmm1
    addsd   %xmm1, %xmm3

    movsd   L_S2(%rbp), %xmm1
    mulsd   .Lc2_6(%rip), %xmm1
    movsd   L_S3(%rbp), %xmm2
    mulsd   .Lc5_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   L_S4(%rbp), %xmm2
    mulsd   .Lcm1_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   L_INV(%rbp), %xmm1
    mulsd   L_A3(%rbp), %xmm1
    addsd   %xmm1, %xmm3        /* up raw */

    movsd   L_FLAT(%rbp), %xmm15
    movsd   %xmm15, %xmm4
    mulsd   %xmm3, %xmm4
    movsd   .Lone(%rip), %xmm5
    subsd   %xmm15, %xmm5
    movsd   L_S2(%rbp), %xmm6
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, L_UP(%rbp)

    /* ---- um computation ---- */
    movsd   L_B1(%rbp), %xmm11
    mulsd   .Lc0_3(%rip), %xmm11   /* a1 = 0.3*b1 */
    movsd   L_B2(%rbp), %xmm12
    mulsd   .Lc0_6(%rip), %xmm12   /* a2 = 0.6*b2 */
    movsd   L_B3(%rbp), %xmm13
    mulsd   .Lc0_1(%rip), %xmm13   /* a3 = 0.1*b3 */
    movsd   %xmm11, L_A1(%rbp)
    movsd   %xmm12, L_A2(%rbp)
    movsd   %xmm13, L_A3(%rbp)
    movsd   %xmm11, %xmm14
    addsd   %xmm12, %xmm14
    addsd   %xmm13, %xmm14
    movsd   .Lone(%rip), %xmm0
    divsd   %xmm14, %xmm0
    movsd   %xmm0, L_INV(%rbp)

    movsd   L_S0(%rbp), %xmm1
    mulsd   .Lcm1_6(%rip), %xmm1
    movsd   L_S1(%rbp), %xmm2
    mulsd   .Lc5_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   L_S2(%rbp), %xmm2
    mulsd   .Lc2_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   L_INV(%rbp), %xmm1
    mulsd   L_A1(%rbp), %xmm1
    movsd   %xmm1, %xmm3

    movsd   L_S1(%rbp), %xmm1
    mulsd   .Lc2_6(%rip), %xmm1
    movsd   L_S2(%rbp), %xmm2
    mulsd   .Lc5_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   L_S3(%rbp), %xmm2
    mulsd   .Lcm1_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   L_INV(%rbp), %xmm1
    mulsd   L_A2(%rbp), %xmm1
    addsd   %xmm1, %xmm3

    movsd   L_S2(%rbp), %xmm1
    mulsd   .Lc11_6(%rip), %xmm1
    movsd   L_S3(%rbp), %xmm2
    mulsd   .Lcm7_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   L_S4(%rbp), %xmm2
    mulsd   .Lc2_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   L_INV(%rbp), %xmm1
    mulsd   L_A3(%rbp), %xmm1
    addsd   %xmm1, %xmm3        /* um raw */

    movsd   L_FLAT(%rbp), %xmm15
    movsd   %xmm15, %xmm4
    mulsd   %xmm3, %xmm4
    movsd   .Lone(%rip), %xmm5
    subsd   %xmm15, %xmm5
    movsd   L_S2(%rbp), %xmm6
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, L_UM(%rbp)

    /* if ((up-s2)*(s2-um) <= 0) up=s2, um=s2 */
    movsd   L_UP(%rbp), %xmm1
    movsd   L_S2(%rbp), %xmm2
    subsd   %xmm2, %xmm1        /* up - s2 */
    movsd   L_S2(%rbp), %xmm3
    movsd   L_UM(%rbp), %xmm4
    subsd   %xmm4, %xmm3        /* s2 - um */
    mulsd   %xmm3, %xmm1
    xorpd   %xmm5, %xmm5
    comisd  %xmm5, %xmm1
    ja      recon_keep
    movsd   L_S2(%rbp), %xmm6
    movsd   %xmm6, L_UP(%rbp)
    movsd   %xmm6, L_UM(%rbp)
recon_keep:
    movq    %r15, %r9
    imulq   $8, %r9, %r9
    movsd   L_UP(%rbp), %xmm7
    movsd   %xmm7, L_QP(%rbp,%r9)
    movsd   L_UM(%rbp), %xmm7
    movsd   %xmm7, L_QM(%rbp,%r9)

    incq    %r15
    jmp     recon_vloop

recon_done:
    /* clamp qp/qm DENS and PRES */
    movsd   L_SMALLDENS(%rbp), %xmm0
    movsd   L_QP(%rbp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, L_QP(%rbp)
    movsd   L_SMALLPRES(%rbp), %xmm0
    movsd   L_QP+32(%rbp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, L_QP+32(%rbp)
    movsd   L_SMALLDENS(%rbp), %xmm0
    movsd   L_QM(%rbp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, L_QM(%rbp)
    movsd   L_SMALLPRES(%rbp), %xmm0
    movsd   L_QM+32(%rbp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, L_QM+32(%rbp)

    /* if (c >= 0) do riemann + viscosity */
    movq    L_C(%rbp), %rax
    cmpq    $0, %rax
    jl      skip_face

    /* a = &Q(c-1,0), b = &Q(c,0) */
    movq    L_Q(%rbp), %rbx
    movq    L_C(%rbp), %rax
    leaq    3(%rax), %rcx       /* c-1+4 */
    imulq   $56, %rcx, %rcx
    addq    %rbx, %rcx
    movq    %rcx, %r8           /* a pointer */
    leaq    4(%rax), %rcx       /* c+4 */
    imulq   $56, %rcx, %rcx
    addq    %rbx, %rcx
    movq    %rcx, %r9           /* b pointer */

    /* F = flux + 5*c */
    movq    L_FLUX(%rbp), %r10
    movq    L_C(%rbp), %rax
    imulq   $5, %rax, %rax
    leaq    (%r10,%rax,8), %r11  /* F pointer */

    /* determine hll flag: hybrid && (shock[c] || shock[c+1]) ; shock index i -> shock[i+1] */
    xorq    %r14, %r14
    movq    L_HYBRID(%rbp), %rax
    testq   %rax, %rax
    jz      hll_done
    movq    L_SHOCK(%rbp), %rbx
    movq    L_C(%rbp), %rax      /* c */
    leaq    1(%rax), %rcx
    movq    (%rbx,%rcx,8), %rdx   /* shock[c+1] -> shock for cell c */
    leaq    2(%rax), %rsi
    movq    (%rbx,%rsi,8), %rsi   /* shock[c+2] -> shock for cell c+1 */
    orq     %rsi, %rdx
    testq   %rdx, %rdx
    setnz   %r14b
    movzbq  %r14b, %r14
hll_done:

    movq    %r8, L_A_PTR(%rbp)
    movq    %r9, L_B_PTR(%rbp)
    movq    %r11, L_F_PTR(%rbp)
    movq    %r14, L_HLLFLAG(%rbp)

    /* ---- inline riemann(prevp, qm, hll, tiny, F) ---- */
    movsd   L_PREVP(%rbp), %xmm0    /* rL */
    movsd   L_PREVP+32(%rbp), %xmm2 /* pL */
    movsd   L_QM(%rbp), %xmm3    /* rR */
    movsd   L_QM+32(%rbp), %xmm5 /* pR */

    movsd   L_TINY(%rbp), %xmm6     /* tiny */

    xorpd   %xmm7, %xmm7
    xor     %eax, %eax
    comisd  %xmm6, %xmm0
    jae     rchk1
    comisd  %xmm7, %xmm0
    jbe     rchk1
    movl    $1, %eax
rchk1:
    comisd  %xmm6, %xmm3
    jae     rchk2
    comisd  %xmm7, %xmm3
    jbe     rchk2
    movl    $1, %eax
rchk2:
    comisd  %xmm6, %xmm2
    jae     rchk3
    comisd  %xmm7, %xmm2
    jbe     rchk3
    movl    $1, %eax
rchk3:
    comisd  %xmm6, %xmm5
    jae     rchk4
    comisd  %xmm7, %xmm5
    jbe     rchk4
    movl    $1, %eax
rchk4:
    testl   %eax, %eax
    jz      riemann_normal
    movq    L_F_PTR(%rbp), %r11
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r11)
    movsd   %xmm0, 8(%r11)
    movsd   %xmm0, 16(%r11)
    movsd   %xmm0, 24(%r11)
    movsd   %xmm0, 32(%r11)
    jmp     riemann_end

riemann_normal:
    movsd   L_PREVP(%rbp), %xmm0
    movsd   L_PREVP+8(%rbp), %xmm1
    movsd   L_PREVP+16(%rbp), %xmm8
    movsd   L_PREVP+24(%rbp), %xmm9
    movsd   L_PREVP+32(%rbp), %xmm2
    movsd   L_PREVP+40(%rbp), %xmm10
    movsd   L_PREVP+48(%rbp), %xmm11

    movsd   L_QM(%rbp), %xmm3
    movsd   L_QM+8(%rbp), %xmm4
    movsd   L_QM+16(%rbp), %xmm12
    movsd   L_QM+24(%rbp), %xmm13
    movsd   L_QM+32(%rbp), %xmm5
    movsd   L_QM+40(%rbp), %xmm14
    movsd   L_QM+48(%rbp), %xmm15

    movsd   %xmm0, L_rL(%rbp)
    movsd   %xmm1, L_uL(%rbp)
    movsd   %xmm8, L_vL(%rbp)
    movsd   %xmm9, L_wL(%rbp)
    movsd   %xmm2, L_pL(%rbp)
    movsd   %xmm10, L_gL(%rbp)
    movsd   %xmm11, L_eL(%rbp)
    movsd   %xmm3, L_rR(%rbp)
    movsd   %xmm4, L_uR(%rbp)
    movsd   %xmm12, L_vR(%rbp)
    movsd   %xmm13, L_wR(%rbp)
    movsd   %xmm5, L_pR(%rbp)
    movsd   %xmm14, L_gR(%rbp)
    movsd   %xmm15, L_eR(%rbp)

    movsd   L_gL(%rbp), %xmm0
    mulsd   L_pL(%rbp), %xmm0
    divsd   L_rL(%rbp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, L_cL(%rbp)

    movsd   L_gR(%rbp), %xmm0
    mulsd   L_pR(%rbp), %xmm0
    divsd   L_rR(%rbp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, L_cR(%rbp)

    movsd   L_uL(%rbp), %xmm0
    subsd   L_cL(%rbp), %xmm0
    movsd   L_uR(%rbp), %xmm1
    subsd   L_cR(%rbp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, L_SL(%rbp)

    movsd   L_uL(%rbp), %xmm0
    addsd   L_cL(%rbp), %xmm0
    movsd   L_uR(%rbp), %xmm1
    addsd   L_cR(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, L_SR(%rbp)

    movsd   L_uL(%rbp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   L_vL(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   L_wL(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, L_u2L(%rbp)

    movsd   L_uR(%rbp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   L_vR(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   L_wR(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, L_u2R(%rbp)

    movsd   L_rL(%rbp), %xmm0
    movsd   %xmm0, L_UL0(%rbp)
    movsd   L_rL(%rbp), %xmm0
    mulsd   L_uL(%rbp), %xmm0
    movsd   %xmm0, L_UL1(%rbp)
    movsd   L_rL(%rbp), %xmm0
    mulsd   L_vL(%rbp), %xmm0
    movsd   %xmm0, L_UL2(%rbp)
    movsd   L_rL(%rbp), %xmm0
    mulsd   L_wL(%rbp), %xmm0
    movsd   %xmm0, L_UL3(%rbp)
    movsd   L_u2L(%rbp), %xmm0
    mulsd   .Lc05(%rip), %xmm0
    mulsd   L_rL(%rbp), %xmm0
    addsd   L_eL(%rbp), %xmm0
    movsd   %xmm0, L_UL4(%rbp)

    movsd   L_rR(%rbp), %xmm0
    movsd   %xmm0, L_UR0(%rbp)
    movsd   L_rR(%rbp), %xmm0
    mulsd   L_uR(%rbp), %xmm0
    movsd   %xmm0, L_UR1(%rbp)
    movsd   L_rR(%rbp), %xmm0
    mulsd   L_vR(%rbp), %xmm0
    movsd   %xmm0, L_UR2(%rbp)
    movsd   L_rR(%rbp), %xmm0
    mulsd   L_wR(%rbp), %xmm0
    movsd   %xmm0, L_UR3(%rbp)
    movsd   L_u2R(%rbp), %xmm0
    mulsd   .Lc05(%rip), %xmm0
    mulsd   L_rR(%rbp), %xmm0
    addsd   L_eR(%rbp), %xmm0
    movsd   %xmm0, L_UR4(%rbp)

    movsd   L_rL(%rbp), %xmm0
    mulsd   L_uL(%rbp), %xmm0
    movsd   %xmm0, L_FL0(%rbp)
    movsd   %xmm0, %xmm1
    mulsd   L_uL(%rbp), %xmm1
    addsd   L_pL(%rbp), %xmm1
    movsd   %xmm1, L_FL1(%rbp)
    movsd   L_FL0(%rbp), %xmm1
    mulsd   L_vL(%rbp), %xmm1
    movsd   %xmm1, L_FL2(%rbp)
    movsd   L_FL0(%rbp), %xmm1
    mulsd   L_wL(%rbp), %xmm1
    movsd   %xmm1, L_FL3(%rbp)
    movsd   L_UL4(%rbp), %xmm1
    addsd   L_pL(%rbp), %xmm1
    mulsd   L_uL(%rbp), %xmm1
    movsd   %xmm1, L_FL4(%rbp)

    movsd   L_rR(%rbp), %xmm0
    mulsd   L_uR(%rbp), %xmm0
    movsd   %xmm0, L_FR0(%rbp)
    movsd   %xmm0, %xmm1
    mulsd   L_uR(%rbp), %xmm1
    addsd   L_pR(%rbp), %xmm1
    movsd   %xmm1, L_FR1(%rbp)
    movsd   L_FR0(%rbp), %xmm1
    mulsd   L_vR(%rbp), %xmm1
    movsd   %xmm1, L_FR2(%rbp)
    movsd   L_FR0(%rbp), %xmm1
    mulsd   L_wR(%rbp), %xmm1
    movsd   %xmm1, L_FR3(%rbp)
    movsd   L_UR4(%rbp), %xmm1
    addsd   L_pR(%rbp), %xmm1
    mulsd   L_uR(%rbp), %xmm1
    movsd   %xmm1, L_FR4(%rbp)

    movq    L_HLLFLAG(%rbp), %rax
    testq   %rax, %rax
    jz      riemann_hllc

    /* HLL path */
    movsd   L_SL(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      hll_useFL
    movsd   L_SR(%rbp), %xmm0
    comisd  %xmm1, %xmm0
    jb      hll_useFR
    jmp     hll_mix
hll_useFL:
    movq    L_F_PTR(%rbp), %r11
    movsd   L_FL0(%rbp), %xmm0
    movsd   %xmm0, (%r11)
    movsd   L_FL1(%rbp), %xmm0
    movsd   %xmm0, 8(%r11)
    movsd   L_FL2(%rbp), %xmm0
    movsd   %xmm0, 16(%r11)
    movsd   L_FL3(%rbp), %xmm0
    movsd   %xmm0, 24(%r11)
    movsd   L_FL4(%rbp), %xmm0
    movsd   %xmm0, 32(%r11)
    jmp     riemann_end
hll_useFR:
    movq    L_F_PTR(%rbp), %r11
    movsd   L_FR0(%rbp), %xmm0
    movsd   %xmm0, (%r11)
    movsd   L_FR1(%rbp), %xmm0
    movsd   %xmm0, 8(%r11)
    movsd   L_FR2(%rbp), %xmm0
    movsd   %xmm0, 16(%r11)
    movsd   L_FR3(%rbp), %xmm0
    movsd   %xmm0, 24(%r11)
    movsd   L_FR4(%rbp), %xmm0
    movsd   %xmm0, 32(%r11)
    jmp     riemann_end
hll_mix:
    movq    L_F_PTR(%rbp), %r11
    movsd   L_SR(%rbp), %xmm9
    movsd   L_SL(%rbp), %xmm10
    movsd   %xmm9, %xmm11
    subsd   %xmm10, %xmm11      /* SR-SL */
    movsd   %xmm9, %xmm12
    mulsd   %xmm10, %xmm12      /* SR*SL */
    xorq    %rcx, %rcx
hll_mix_loop:
    cmpq    $5, %rcx
    jge     riemann_end
    movq    %rcx, %rdx
    imulq   $8, %rdx, %rdx
    movsd   L_FL0(%rbp,%rdx), %xmm0
    mulsd   %xmm9, %xmm0
    movsd   L_FR0(%rbp,%rdx), %xmm1
    mulsd   %xmm10, %xmm1
    subsd   %xmm1, %xmm0
    movsd   L_UR0(%rbp,%rdx), %xmm2
    movsd   L_UL0(%rbp,%rdx), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm12, %xmm2
    addsd   %xmm2, %xmm0
    divsd   %xmm11, %xmm0
    movsd   %xmm0, (%r11,%rdx)
    incq    %rcx
    jmp     hll_mix_loop

riemann_hllc:
    movsd   L_SL(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jb      hllc_notSL
    movq    L_F_PTR(%rbp), %r11
    movsd   L_FL0(%rbp), %xmm0
    movsd   %xmm0, (%r11)
    movsd   L_FL1(%rbp), %xmm0
    movsd   %xmm0, 8(%r11)
    movsd   L_FL2(%rbp), %xmm0
    movsd   %xmm0, 16(%r11)
    movsd   L_FL3(%rbp), %xmm0
    movsd   %xmm0, 24(%r11)
    movsd   L_FL4(%rbp), %xmm0
    movsd   %xmm0, 32(%r11)
    jmp     riemann_end
hllc_notSL:
    movsd   L_SR(%rbp), %xmm0
    subsd   L_uR(%rbp), %xmm0
    movsd   L_rR(%rbp), %xmm1
    mulsd   L_uR(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   L_SL(%rbp), %xmm2
    subsd   L_uL(%rbp), %xmm2
    movsd   L_rL(%rbp), %xmm3
    mulsd   L_uL(%rbp), %xmm3
    mulsd   %xmm2, %xmm3
    subsd   %xmm3, %xmm1
    addsd   L_pL(%rbp), %xmm1
    subsd   L_pR(%rbp), %xmm1
    movsd   %xmm1, L_T1(%rbp)

    movsd   L_SR(%rbp), %xmm0
    subsd   L_uR(%rbp), %xmm0
    mulsd   L_rR(%rbp), %xmm0
    movsd   L_SL(%rbp), %xmm1
    subsd   L_uL(%rbp), %xmm1
    mulsd   L_rL(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, L_T2(%rbp)

    movsd   L_T1(%rbp), %xmm0
    divsd   L_T2(%rbp), %xmm0
    movsd   %xmm0, L_qs(%rbp)

    movsd   L_SL(%rbp), %xmm0
    subsd   L_uL(%rbp), %xmm0
    movsd   %xmm0, L_nL(%rbp)
    movsd   L_SL(%rbp), %xmm0
    subsd   L_qs(%rbp), %xmm0
    movsd   %xmm0, L_dL(%rbp)
    movsd   L_SR(%rbp), %xmm0
    subsd   L_uR(%rbp), %xmm0
    movsd   %xmm0, L_nR(%rbp)
    movsd   L_SR(%rbp), %xmm0
    subsd   L_qs(%rbp), %xmm0
    movsd   %xmm0, L_dR(%rbp)

    movsd   L_qs(%rbp), %xmm0
    subsd   L_uL(%rbp), %xmm0
    mulsd   L_nL(%rbp), %xmm0
    mulsd   L_rL(%rbp), %xmm0
    addsd   L_pL(%rbp), %xmm0
    movsd   %xmm0, L_ps(%rbp)

    movsd   L_qs(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jb      hllc_qsneg

    movsd   L_SL(%rbp), %xmm0
    movsd   %xmm0, L_S(%rbp)
    movsd   L_UL0(%rbp), %xmm0
    mulsd   L_nL(%rbp), %xmm0
    divsd   L_dL(%rbp), %xmm0
    movsd   %xmm0, L_US0(%rbp)
    movsd   %xmm0, %xmm1
    mulsd   L_qs(%rbp), %xmm1
    movsd   %xmm1, L_US1(%rbp)
    movsd   L_UL2(%rbp), %xmm0
    mulsd   L_nL(%rbp), %xmm0
    divsd   L_dL(%rbp), %xmm0
    movsd   %xmm0, L_US2(%rbp)
    movsd   L_UL3(%rbp), %xmm0
    mulsd   L_nL(%rbp), %xmm0
    divsd   L_dL(%rbp), %xmm0
    movsd   %xmm0, L_US3(%rbp)
    movsd   L_UL4(%rbp), %xmm0
    mulsd   L_nL(%rbp), %xmm0
    divsd   L_dL(%rbp), %xmm0
    movsd   L_ps(%rbp), %xmm1
    mulsd   L_qs(%rbp), %xmm1
    movsd   L_pL(%rbp), %xmm2
    mulsd   L_uL(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    divsd   L_dL(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, L_US4(%rbp)

    movq    L_F_PTR(%rbp), %r11
    movsd   L_S(%rbp), %xmm9
    xorq    %rcx, %rcx
hllc_L_loop:
    cmpq    $5, %rcx
    jge     riemann_end
    movq    %rcx, %rdx
    imulq   $8, %rdx, %rdx
    movsd   L_US0(%rbp,%rdx), %xmm0
    movsd   L_UL0(%rbp,%rdx), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   %xmm9, %xmm0
    movsd   L_FL0(%rbp,%rdx), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r11,%rdx)
    incq    %rcx
    jmp     hllc_L_loop

hllc_qsneg:
    movsd   L_SR(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jb      hllc_use_FR_only

    movsd   L_SR(%rbp), %xmm0
    movsd   %xmm0, L_S(%rbp)
    movsd   L_UR0(%rbp), %xmm0
    mulsd   L_nR(%rbp), %xmm0
    divsd   L_dR(%rbp), %xmm0
    movsd   %xmm0, L_US0(%rbp)
    movsd   %xmm0, %xmm1
    mulsd   L_qs(%rbp), %xmm1
    movsd   %xmm1, L_US1(%rbp)
    movsd   L_UR2(%rbp), %xmm0
    mulsd   L_nR(%rbp), %xmm0
    divsd   L_dR(%rbp), %xmm0
    movsd   %xmm0, L_US2(%rbp)
    movsd   L_UR3(%rbp), %xmm0
    mulsd   L_nR(%rbp), %xmm0
    divsd   L_dR(%rbp), %xmm0
    movsd   %xmm0, L_US3(%rbp)
    movsd   L_UR4(%rbp), %xmm0
    mulsd   L_nR(%rbp), %xmm0
    divsd   L_dR(%rbp), %xmm0
    movsd   L_ps(%rbp), %xmm1
    mulsd   L_qs(%rbp), %xmm1
    movsd   L_pR(%rbp), %xmm2
    mulsd   L_uR(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    divsd   L_dR(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, L_US4(%rbp)

    movq    L_F_PTR(%rbp), %r11
    movsd   L_S(%rbp), %xmm9
    xorq    %rcx, %rcx
hllc_R_loop:
    cmpq    $5, %rcx
    jge     riemann_end
    movq    %rcx, %rdx
    imulq   $8, %rdx, %rdx
    movsd   L_US0(%rbp,%rdx), %xmm0
    movsd   L_UR0(%rbp,%rdx), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   %xmm9, %xmm0
    movsd   L_FR0(%rbp,%rdx), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r11,%rdx)
    incq    %rcx
    jmp     hllc_R_loop

hllc_use_FR_only:
    movq    L_F_PTR(%rbp), %r11
    movsd   L_FR0(%rbp), %xmm0
    movsd   %xmm0, (%r11)
    movsd   L_FR1(%rbp), %xmm0
    movsd   %xmm0, 8(%r11)
    movsd   L_FR2(%rbp), %xmm0
    movsd   %xmm0, 16(%r11)
    movsd   L_FR3(%rbp), %xmm0
    movsd   %xmm0, 24(%r11)
    movsd   L_FR4(%rbp), %xmm0
    movsd   %xmm0, 32(%r11)

riemann_end:
    /* ---- viscosity addition ---- */
    movq    L_A_PTR(%rbp), %r8
    movq    L_B_PTR(%rbp), %r9
    movq    L_F_PTR(%rbp), %r11

    movsd   Q_VELX(%r9), %xmm0
    movsd   Q_VELX(%r8), %xmm1
    subsd   %xmm1, %xmm0
    xorpd   %xmm2, %xmm2
    subsd   %xmm0, %xmm2
    xorpd   %xmm3, %xmm3
    maxsd   %xmm3, %xmm2
    movsd   L_CVISC(%rbp), %xmm4
    mulsd   %xmm2, %xmm4

    movsd   Q_VELX(%r8), %xmm5
    mulsd   %xmm5, %xmm5
    movsd   Q_VELY(%r8), %xmm6
    mulsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    movsd   Q_VELZ(%r8), %xmm6
    mulsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    mulsd   .Lc05(%rip), %xmm5
    mulsd   Q_DENS(%r8), %xmm5
    addsd   Q_RHOE(%r8), %xmm5
    movsd   %xmm5, L_ea(%rbp)

    movsd   Q_VELX(%r9), %xmm5
    mulsd   %xmm5, %xmm5
    movsd   Q_VELY(%r9), %xmm6
    mulsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    movsd   Q_VELZ(%r9), %xmm6
    mulsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    mulsd   .Lc05(%rip), %xmm5
    mulsd   Q_DENS(%r9), %xmm5
    addsd   Q_RHOE(%r9), %xmm5
    movsd   %xmm5, L_eb(%rbp)

    movsd   Q_DENS(%r8), %xmm5
    subsd   Q_DENS(%r9), %xmm5
    mulsd   %xmm4, %xmm5
    addsd   (%r11), %xmm5
    movsd   %xmm5, (%r11)

    movsd   Q_DENS(%r8), %xmm5
    mulsd   Q_VELX(%r8), %xmm5
    movsd   Q_DENS(%r9), %xmm6
    mulsd   Q_VELX(%r9), %xmm6
    subsd   %xmm6, %xmm5
    mulsd   %xmm4, %xmm5
    addsd   8(%r11), %xmm5
    movsd   %xmm5, 8(%r11)

    movsd   Q_DENS(%r8), %xmm5
    mulsd   Q_VELY(%r8), %xmm5
    movsd   Q_DENS(%r9), %xmm6
    mulsd   Q_VELY(%r9), %xmm6
    subsd   %xmm6, %xmm5
    mulsd   %xmm4, %xmm5
    addsd   16(%r11), %xmm5
    movsd   %xmm5, 16(%r11)

    movsd   Q_DENS(%r8), %xmm5
    mulsd   Q_VELZ(%r8), %xmm5
    movsd   Q_DENS(%r9), %xmm6
    mulsd   Q_VELZ(%r9), %xmm6
    subsd   %xmm6, %xmm5
    mulsd   %xmm4, %xmm5
    addsd   24(%r11), %xmm5
    movsd   %xmm5, 24(%r11)

    movsd   L_ea(%rbp), %xmm5
    subsd   L_eb(%rbp), %xmm5
    mulsd   %xmm4, %xmm5
    addsd   32(%r11), %xmm5
    movsd   %xmm5, 32(%r11)

skip_face:
    /* prevp[v] = qp[v] for v=0..6 */
    movq    $0, %rcx
copy_prevp:
    cmpq    $7, %rcx
    jge     copy_prevp_done
    movq    %rcx, %rax
    imulq   $8, %rax, %rax
    movsd   L_QP(%rbp,%rax), %xmm0
    movsd   %xmm0, L_PREVP(%rbp,%rax)
    incq    %rcx
    jmp     copy_prevp
copy_prevp_done:

    incq    L_C(%rbp)
    jmp     faceflux_loop

faceflux_done:
    add     $FR_SIZE, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size spark_faceflux, .-spark_faceflux

.section .rodata
.align 16
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
.align 8
.Lone:      .double 1.0
.Leps99:    .double 1e-99
.Lc085:     .double 0.85
.Lc075:     .double 0.75
.Lc050:     .double 0.5
.Lc010:     .double 0.10
.Lc4:       .double 4.0
.Lc3:       .double 3.0
.L13_12:    .double 1.0833333333333333
.Lc025:     .double 0.25
.Lc1e_36:   .double 1e-36
.Lc0_1:     .double 0.1
.Lc0_6:     .double 0.6
.Lc0_3:     .double 0.3
.Lc2_6:     .double 0.3333333333333333
.Lcm7_6:    .double -1.1666666666666667
.Lc11_6:    .double 1.8333333333333333
.Lcm1_6:    .double -0.16666666666666666
.Lc5_6:     .double 0.8333333333333334
.Lc05:      .double 0.5
