    .equ ARG_HYBRID,   -48
    .equ ARG_TINY,     -56
    .equ ARG_SMALLDENS,-64
    .equ ARG_SMALLPRES,-72
    .equ ARG_CVISC,    -80
    .equ CUR_F,        -88
    .equ CUR_HLL,      -96
    .equ FLAT_M,      -104
    .equ FLAT_Z,      -112

    .equ PREVP,       -176
    .equ QM,          -240
    .equ QP,          -304
    .equ UL,          -368
    .equ UR,          -432
    .equ FL,          -496
    .equ FR,          -560
    .equ US,          -624

    .equ RL,          -632
    .equ ULX,         -640
    .equ PL,          -648
    .equ RR,          -656
    .equ URX,         -664
    .equ PR,          -672
    .equ CL,          -680
    .equ CR,          -688
    .equ SL,          -696
    .equ SR,          -704
    .equ QS,          -712
    .equ NL,          -720
    .equ DL,          -728
    .equ NR,          -736
    .equ DR,          -744
    .equ PSVAL,       -752
    .equ SSEL,        -760

    .equ S0,          -768
    .equ S1,          -776
    .equ S2,          -784
    .equ S3,          -792
    .equ S4,          -800
    .equ B1,          -808
    .equ B2,          -816
    .equ B3,          -824
    .equ TAU,         -832
    .equ A1,          -840
    .equ A2,          -848
    .equ A3,          -856
    .equ INV,         -864
    .equ UP,          -872
    .equ UM,          -880
    .equ FPTR,        -888
    .equ AVISC,       -896
    .equ EA,          -904
    .equ EB,          -912

    .text
    .p2align 4
    .globl spark_faceflux
    .type spark_faceflux, @function
spark_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $904, %rsp

    movq    %rdi, %rbx              # n
    movq    %rsi, %r12              # q
    movq    %rdx, %r13              # shock
    movq    %r8,  %r14              # flux
    movq    %rcx, ARG_HYBRID(%rbp)
    movsd   %xmm0, ARG_TINY(%rbp)
    movsd   %xmm1, ARG_SMALLDENS(%rbp)
    movsd   %xmm2, ARG_SMALLPRES(%rbp)
    movsd   %xmm3, ARG_CVISC(%rbp)

    movq    $-1, %r15               # c = -1

.Lmain_loop:
    # ------------------------------------------------------------------
    # flattening(q, c)
    # ------------------------------------------------------------------
    movsd   .LC_one(%rip), %xmm0
    movsd   %xmm0, FLAT_M(%rbp)
    leaq    -1(%r15), %r10          # ii = c - 1
    leaq     1(%r15), %r9           # final ii = c + 1

.Lflat_loop:
    leaq    4(%r10), %rax
    imulq   $56, %rax, %rax
    leaq    (%r12,%rax), %r11       # base of cell ii

    movsd   88(%r11), %xmm0         # Q(ii+1,PRES)
    subsd   -24(%r11), %xmm0        # - Q(ii-1,PRES)
    movsd   144(%r11), %xmm1        # Q(ii+2,PRES)
    subsd   -80(%r11), %xmm1        # - Q(ii-2,PRES)
    andpd   .LC_abs(%rip), %xmm0    # ad
    andpd   .LC_abs(%rip), %xmm1    # ad2

    movsd   .LC_eps99(%rip), %xmm2
    comisd  %xmm2, %xmm1
    ja      .Lflat_den_ready
    movapd  %xmm2, %xmm1
.Lflat_den_ready:
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2            # beta = ad / max(ad2,1e-99)

    movsd   40(%r11), %xmm3         # gamma
    mulsd   32(%r11), %xmm3         # gamma * pressure
    movapd  %xmm0, %xmm4
    divsd   %xmm3, %xmm4
    movsd   %xmm4, FLAT_Z(%rbp)     # z

    movsd   .LC_085(%rip), %xmm5
    subsd   %xmm2, %xmm5
    movsd   .LC_085(%rip), %xmm6
    subsd   .LC_075(%rip), %xmm6
    divsd   %xmm6, %xmm5            # f = (0.85-beta)/(0.85-0.75)

    comisd  .LC_one(%rip), %xmm5
    jp      .Lflat_f_set_one
    jae     .Lflat_f_set_one
    jmp     .Lflat_f_clamp_low
.Lflat_f_set_one:
    movsd   .LC_one(%rip), %xmm5
.Lflat_f_clamp_low:
    comisd  .LC_zero(%rip), %xmm5
    ja      .Lflat_velocity_test
    xorpd   %xmm5, %xmm5

.Lflat_velocity_test:
    movsd   64(%r11), %xmm6         # Q(ii+1,VELX)
    comisd  -48(%r11), %xmm6        # compare with Q(ii-1,VELX)
    jp      .Lflat_uncompressed
    jae     .Lflat_uncompressed

    movsd   .LC_075(%rip), %xmm6
    subsd   FLAT_Z(%rbp), %xmm6
    divsd   .LC_half(%rip), %xmm6   # fz = (0.75-z)/0.5

    comisd  .LC_one(%rip), %xmm6
    jp      .Lflat_fz_set_one
    jae     .Lflat_fz_set_one
    jmp     .Lflat_fz_ready
.Lflat_fz_set_one:
    movsd   .LC_one(%rip), %xmm6
.Lflat_fz_ready:
    comisd  %xmm6, %xmm5
    ja      .Lflat_update_m         # retain f if f > fz
    movapd  %xmm6, %xmm5
    jmp     .Lflat_update_m

.Lflat_uncompressed:
    movsd   .LC_one(%rip), %xmm5

.Lflat_update_m:
    movsd   FLAT_M(%rbp), %xmm7
    comisd  %xmm5, %xmm7
    jp      .Lflat_use_f
    jb      .Lflat_m_ready          # m < f: retain m
.Lflat_use_f:
    movapd  %xmm5, %xmm7
.Lflat_m_ready:
    movsd   %xmm7, FLAT_M(%rbp)

    incq    %r10
    cmpq    %r9, %r10
    jle     .Lflat_loop

    movsd   FLAT_M(%rbp), %xmm0
    movsd   %xmm0, CUR_F(%rbp)

    # ------------------------------------------------------------------
    # reconstruct(q, c, f, ...)
    # r8 = base of cell c, r10 = byte offset of component v
    # ------------------------------------------------------------------
    leaq    4(%r15), %rax
    imulq   $56, %rax, %rax
    leaq    (%r12,%rax), %r8
    xorl    %r10d, %r10d

.Lrec_component_loop:
    movsd   -112(%r8,%r10,1), %xmm0
    movsd   %xmm0, S0(%rbp)
    movsd   -56(%r8,%r10,1), %xmm0
    movsd   %xmm0, S1(%rbp)
    movsd   0(%r8,%r10,1), %xmm0
    movsd   %xmm0, S2(%rbp)
    movsd   56(%r8,%r10,1), %xmm0
    movsd   %xmm0, S3(%rbp)
    movsd   112(%r8,%r10,1), %xmm0
    movsd   %xmm0, S4(%rbp)

    # b1
    movsd   S1(%rbp), %xmm0
    mulsd   .LC_two(%rip), %xmm0
    movsd   S0(%rbp), %xmm1
    subsd   %xmm0, %xmm1
    addsd   S2(%rbp), %xmm1         # t

    movsd   S1(%rbp), %xmm2
    mulsd   .LC_four(%rip), %xmm2
    movsd   S0(%rbp), %xmm3
    subsd   %xmm2, %xmm3
    movsd   S2(%rbp), %xmm2
    mulsd   .LC_three(%rip), %xmm2
    addsd   %xmm2, %xmm3            # u

    movapd  %xmm1, %xmm4
    mulsd   %xmm4, %xmm4
    mulsd   .LC_13_12(%rip), %xmm4
    movapd  %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .LC_quarter(%rip), %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, B1(%rbp)

    # b2
    movsd   S2(%rbp), %xmm0
    mulsd   .LC_two(%rip), %xmm0
    movsd   S1(%rbp), %xmm1
    subsd   %xmm0, %xmm1
    addsd   S3(%rbp), %xmm1         # t
    movsd   S1(%rbp), %xmm3
    subsd   S3(%rbp), %xmm3         # u

    movapd  %xmm1, %xmm4
    mulsd   %xmm4, %xmm4
    mulsd   .LC_13_12(%rip), %xmm4
    movapd  %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .LC_quarter(%rip), %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, B2(%rbp)

    # b3
    movsd   S3(%rbp), %xmm0
    mulsd   .LC_two(%rip), %xmm0
    movsd   S2(%rbp), %xmm1
    subsd   %xmm0, %xmm1
    addsd   S4(%rbp), %xmm1         # t

    movsd   S3(%rbp), %xmm2
    mulsd   .LC_four(%rip), %xmm2
    movsd   S2(%rbp), %xmm3
    mulsd   .LC_three(%rip), %xmm3
    subsd   %xmm2, %xmm3
    addsd   S4(%rbp), %xmm3         # u

    movapd  %xmm1, %xmm4
    mulsd   %xmm4, %xmm4
    mulsd   .LC_13_12(%rip), %xmm4
    movapd  %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .LC_quarter(%rip), %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, B3(%rbp)

    movsd   B1(%rbp), %xmm0
    subsd   B3(%rbp), %xmm0
    andpd   .LC_abs(%rip), %xmm0
    movsd   %xmm0, TAU(%rbp)

    # Nonlinear smoothness factors.
    movsd   B1(%rbp), %xmm0
    addsd   .LC_eps36(%rip), %xmm0
    movsd   TAU(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   .LC_one(%rip), %xmm1
    movsd   %xmm1, B1(%rbp)

    movsd   B2(%rbp), %xmm0
    addsd   .LC_eps36(%rip), %xmm0
    movsd   TAU(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   .LC_one(%rip), %xmm1
    movsd   %xmm1, B2(%rbp)

    movsd   B3(%rbp), %xmm0
    addsd   .LC_eps36(%rip), %xmm0
    movsd   TAU(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   .LC_one(%rip), %xmm1
    movsd   %xmm1, B3(%rbp)

    # ----------------------------- up -----------------------------
    movsd   B1(%rbp), %xmm0
    mulsd   .LC_0_1(%rip), %xmm0
    movsd   %xmm0, A1(%rbp)
    movsd   B2(%rbp), %xmm0
    mulsd   .LC_0_6(%rip), %xmm0
    movsd   %xmm0, A2(%rbp)
    movsd   B3(%rbp), %xmm0
    mulsd   .LC_0_3(%rip), %xmm0
    movsd   %xmm0, A3(%rbp)

    movsd   A1(%rbp), %xmm0
    addsd   A2(%rbp), %xmm0
    addsd   A3(%rbp), %xmm0
    movsd   .LC_one(%rip), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, INV(%rbp)

    # First up candidate.
    movsd   S0(%rbp), %xmm0
    mulsd   .LC_2_6(%rip), %xmm0
    movsd   S1(%rbp), %xmm1
    mulsd   .LC_m7_6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   S2(%rbp), %xmm1
    mulsd   .LC_11_6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   INV(%rbp), %xmm1
    mulsd   A1(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, UP(%rbp)

    # Second up candidate.
    movsd   S1(%rbp), %xmm0
    mulsd   .LC_m1_6(%rip), %xmm0
    movsd   S2(%rbp), %xmm1
    mulsd   .LC_5_6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   S3(%rbp), %xmm1
    mulsd   .LC_2_6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   INV(%rbp), %xmm1
    mulsd   A2(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   UP(%rbp), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, UP(%rbp)

    # Third up candidate.
    movsd   S2(%rbp), %xmm0
    mulsd   .LC_2_6(%rip), %xmm0
    movsd   S3(%rbp), %xmm1
    mulsd   .LC_5_6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   S4(%rbp), %xmm1
    mulsd   .LC_m1_6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   INV(%rbp), %xmm1
    mulsd   A3(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   UP(%rbp), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, UP(%rbp)

    movsd   .LC_one(%rip), %xmm0
    subsd   CUR_F(%rbp), %xmm0
    mulsd   S2(%rbp), %xmm0
    movsd   CUR_F(%rbp), %xmm1
    mulsd   UP(%rbp), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, UP(%rbp)

    # ----------------------------- um -----------------------------
    movsd   B1(%rbp), %xmm0
    mulsd   .LC_0_3(%rip), %xmm0
    movsd   %xmm0, A1(%rbp)
    movsd   B2(%rbp), %xmm0
    mulsd   .LC_0_6(%rip), %xmm0
    movsd   %xmm0, A2(%rbp)
    movsd   B3(%rbp), %xmm0
    mulsd   .LC_0_1(%rip), %xmm0
    movsd   %xmm0, A3(%rbp)

    movsd   A1(%rbp), %xmm0
    addsd   A2(%rbp), %xmm0
    addsd   A3(%rbp), %xmm0
    movsd   .LC_one(%rip), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, INV(%rbp)

    # First um candidate.
    movsd   S0(%rbp), %xmm0
    mulsd   .LC_m1_6(%rip), %xmm0
    movsd   S1(%rbp), %xmm1
    mulsd   .LC_5_6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   S2(%rbp), %xmm1
    mulsd   .LC_2_6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   INV(%rbp), %xmm1
    mulsd   A1(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, UM(%rbp)

    # Second um candidate.
    movsd   S1(%rbp), %xmm0
    mulsd   .LC_2_6(%rip), %xmm0
    movsd   S2(%rbp), %xmm1
    mulsd   .LC_5_6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   S3(%rbp), %xmm1
    mulsd   .LC_m1_6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   INV(%rbp), %xmm1
    mulsd   A2(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   UM(%rbp), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, UM(%rbp)

    # Third um candidate.
    movsd   S2(%rbp), %xmm0
    mulsd   .LC_11_6(%rip), %xmm0
    movsd   S3(%rbp), %xmm1
    mulsd   .LC_m7_6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   S4(%rbp), %xmm1
    mulsd   .LC_2_6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   INV(%rbp), %xmm1
    mulsd   A3(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   UM(%rbp), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, UM(%rbp)

    movsd   .LC_one(%rip), %xmm0
    subsd   CUR_F(%rbp), %xmm0
    mulsd   S2(%rbp), %xmm0
    movsd   CUR_F(%rbp), %xmm1
    mulsd   UM(%rbp), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, UM(%rbp)

    # Monotonicity limiter.
    movsd   UP(%rbp), %xmm0
    subsd   S2(%rbp), %xmm0
    movsd   S2(%rbp), %xmm1
    subsd   UM(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    comisd  .LC_zero(%rip), %xmm0
    jp      .Lrec_store_component
    ja      .Lrec_store_component
    movsd   S2(%rbp), %xmm0
    movsd   %xmm0, UP(%rbp)
    movsd   %xmm0, UM(%rbp)

.Lrec_store_component:
    movsd   UP(%rbp), %xmm0
    movsd   %xmm0, QP(%rbp,%r10,1)
    movsd   UM(%rbp), %xmm0
    movsd   %xmm0, QM(%rbp,%r10,1)

    addq    $8, %r10
    cmpq    $56, %r10
    jne     .Lrec_component_loop

    # Density and pressure floors.
    movsd   QP(%rbp), %xmm0
    comisd  ARG_SMALLDENS(%rbp), %xmm0
    jp      .Lclamp_qp_pressure
    jae     .Lclamp_qp_pressure
    movsd   ARG_SMALLDENS(%rbp), %xmm0
    movsd   %xmm0, QP(%rbp)
.Lclamp_qp_pressure:
    movsd   QP+32(%rbp), %xmm0
    comisd  ARG_SMALLPRES(%rbp), %xmm0
    jp      .Lclamp_qm_density
    jae     .Lclamp_qm_density
    movsd   ARG_SMALLPRES(%rbp), %xmm0
    movsd   %xmm0, QP+32(%rbp)

.Lclamp_qm_density:
    movsd   QM(%rbp), %xmm0
    comisd  ARG_SMALLDENS(%rbp), %xmm0
    jp      .Lclamp_qm_pressure
    jae     .Lclamp_qm_pressure
    movsd   ARG_SMALLDENS(%rbp), %xmm0
    movsd   %xmm0, QM(%rbp)
.Lclamp_qm_pressure:
    movsd   QM+32(%rbp), %xmm0
    comisd  ARG_SMALLPRES(%rbp), %xmm0
    jp      .Lreconstruct_done
    jae     .Lreconstruct_done
    movsd   ARG_SMALLPRES(%rbp), %xmm0
    movsd   %xmm0, QM+32(%rbp)

.Lreconstruct_done:
    cmpq    $0, %r15
    jl      .Ladvance

    # ------------------------------------------------------------------
    # riemann(prevp, qm, hll, tiny, flux + 5*c)
    # ------------------------------------------------------------------
    movq    %r15, %rax
    imulq   $40, %rax, %rax
    leaq    (%r14,%rax), %rdi
    movq    %rdi, FPTR(%rbp)

    movsd   PREVP(%rbp), %xmm0
    movsd   %xmm0, RL(%rbp)
    movsd   PREVP+8(%rbp), %xmm0
    movsd   %xmm0, ULX(%rbp)
    movsd   PREVP+32(%rbp), %xmm0
    movsd   %xmm0, PL(%rbp)
    movsd   QM(%rbp), %xmm0
    movsd   %xmm0, RR(%rbp)
    movsd   QM+8(%rbp), %xmm0
    movsd   %xmm0, URX(%rbp)
    movsd   QM+32(%rbp), %xmm0
    movsd   %xmm0, PR(%rbp)

    # Near-vacuum test.
    movsd   RL(%rbp), %xmm0
    comisd  ARG_TINY(%rbp), %xmm0
    jae     .Ltiny_check_rr
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      .Lri_zero
.Ltiny_check_rr:
    movsd   RR(%rbp), %xmm0
    comisd  ARG_TINY(%rbp), %xmm0
    jae     .Ltiny_check_pl
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      .Lri_zero
.Ltiny_check_pl:
    movsd   PL(%rbp), %xmm0
    comisd  ARG_TINY(%rbp), %xmm0
    jae     .Ltiny_check_pr
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      .Lri_zero
.Ltiny_check_pr:
    movsd   PR(%rbp), %xmm0
    comisd  ARG_TINY(%rbp), %xmm0
    jae     .Ltiny_checks_done
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      .Lri_zero

.Ltiny_checks_done:
    # Sound speeds and outer wave speeds.
    movsd   PREVP+40(%rbp), %xmm0
    mulsd   PL(%rbp), %xmm0
    divsd   RL(%rbp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, CL(%rbp)

    movsd   QM+40(%rbp), %xmm0
    mulsd   PR(%rbp), %xmm0
    divsd   RR(%rbp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, CR(%rbp)

    movsd   ULX(%rbp), %xmm0
    subsd   CL(%rbp), %xmm0
    movsd   URX(%rbp), %xmm1
    subsd   CR(%rbp), %xmm1
    comisd  %xmm1, %xmm0
    jb      .Lsl_ready
    movapd  %xmm1, %xmm0
.Lsl_ready:
    movsd   %xmm0, SL(%rbp)

    movsd   ULX(%rbp), %xmm0
    addsd   CL(%rbp), %xmm0
    movsd   URX(%rbp), %xmm1
    addsd   CR(%rbp), %xmm1
    comisd  %xmm1, %xmm0
    ja      .Lsr_ready
    movapd  %xmm1, %xmm0
.Lsr_ready:
    movsd   %xmm0, SR(%rbp)

    # Conserved left state.
    movsd   RL(%rbp), %xmm0
    movsd   %xmm0, UL(%rbp)
    mulsd   ULX(%rbp), %xmm0
    movsd   %xmm0, UL+8(%rbp)
    movsd   RL(%rbp), %xmm0
    mulsd   PREVP+16(%rbp), %xmm0
    movsd   %xmm0, UL+16(%rbp)
    movsd   RL(%rbp), %xmm0
    mulsd   PREVP+24(%rbp), %xmm0
    movsd   %xmm0, UL+24(%rbp)

    movsd   PREVP+8(%rbp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   PREVP+16(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   PREVP+24(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   RL(%rbp), %xmm1
    mulsd   .LC_half(%rip), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   PREVP+48(%rbp), %xmm1
    movsd   %xmm1, UL+32(%rbp)

    # Conserved right state.
    movsd   RR(%rbp), %xmm0
    movsd   %xmm0, UR(%rbp)
    mulsd   URX(%rbp), %xmm0
    movsd   %xmm0, UR+8(%rbp)
    movsd   RR(%rbp), %xmm0
    mulsd   QM+16(%rbp), %xmm0
    movsd   %xmm0, UR+16(%rbp)
    movsd   RR(%rbp), %xmm0
    mulsd   QM+24(%rbp), %xmm0
    movsd   %xmm0, UR+24(%rbp)

    movsd   QM+8(%rbp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   QM+16(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   QM+24(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   RR(%rbp), %xmm1
    mulsd   .LC_half(%rip), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   QM+48(%rbp), %xmm1
    movsd   %xmm1, UR+32(%rbp)

    # Physical flux on the left.
    movsd   RL(%rbp), %xmm0
    mulsd   ULX(%rbp), %xmm0
    movsd   %xmm0, FL(%rbp)
    movapd  %xmm0, %xmm1
    mulsd   ULX(%rbp), %xmm1
    addsd   PL(%rbp), %xmm1
    movsd   %xmm1, FL+8(%rbp)
    movapd  %xmm0, %xmm1
    mulsd   PREVP+16(%rbp), %xmm1
    movsd   %xmm1, FL+16(%rbp)
    movapd  %xmm0, %xmm1
    mulsd   PREVP+24(%rbp), %xmm1
    movsd   %xmm1, FL+24(%rbp)
    movsd   UL+32(%rbp), %xmm1
    addsd   PL(%rbp), %xmm1
    mulsd   ULX(%rbp), %xmm1
    movsd   %xmm1, FL+32(%rbp)

    # Physical flux on the right.
    movsd   RR(%rbp), %xmm0
    mulsd   URX(%rbp), %xmm0
    movsd   %xmm0, FR(%rbp)
    movapd  %xmm0, %xmm1
    mulsd   URX(%rbp), %xmm1
    addsd   PR(%rbp), %xmm1
    movsd   %xmm1, FR+8(%rbp)
    movapd  %xmm0, %xmm1
    mulsd   QM+16(%rbp), %xmm1
    movsd   %xmm1, FR+16(%rbp)
    movapd  %xmm0, %xmm1
    mulsd   QM+24(%rbp), %xmm1
    movsd   %xmm1, FR+24(%rbp)
    movsd   UR+32(%rbp), %xmm1
    addsd   PR(%rbp), %xmm1
    mulsd   URX(%rbp), %xmm1
    movsd   %xmm1, FR+32(%rbp)

    # hll = hybrid && (shock[c] || shock[c+1])
    movq    $0, CUR_HLL(%rbp)
    cmpq    $0, ARG_HYBRID(%rbp)
    je      .Lhll_decided
    movq    0(%r13,%r15,8), %rax
    orq     8(%r13,%r15,8), %rax
    je      .Lhll_decided
    movq    $1, CUR_HLL(%rbp)
.Lhll_decided:
    cmpq    $0, CUR_HLL(%rbp)
    je      .Lri_hllc

    # HLL solver.
    movsd   SL(%rbp), %xmm0
    comisd  .LC_zero(%rip), %xmm0
    ja      .Lcopy_fl
    movsd   SR(%rbp), %xmm0
    comisd  .LC_zero(%rip), %xmm0
    jb      .Lcopy_fr

    xorl    %r10d, %r10d
    movq    FPTR(%rbp), %rdi
.Lhll_component_loop:
    movsd   SR(%rbp), %xmm0
    mulsd   FL(%rbp,%r10,1), %xmm0
    movsd   SL(%rbp), %xmm1
    mulsd   FR(%rbp,%r10,1), %xmm1
    subsd   %xmm1, %xmm0

    movsd   SR(%rbp), %xmm1
    mulsd   SL(%rbp), %xmm1
    movsd   UR(%rbp,%r10,1), %xmm2
    subsd   UL(%rbp,%r10,1), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    movsd   SR(%rbp), %xmm1
    subsd   SL(%rbp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 0(%rdi,%r10,1)

    addq    $8, %r10
    cmpq    $40, %r10
    jne     .Lhll_component_loop
    jmp     .Lriemann_done

.Lri_hllc:
    movsd   SL(%rbp), %xmm0
    comisd  .LC_zero(%rip), %xmm0
    jae     .Lcopy_fl

    # Contact wave speed qs.
    movsd   SR(%rbp), %xmm4
    subsd   URX(%rbp), %xmm4        # SR-uR
    movsd   SL(%rbp), %xmm5
    subsd   ULX(%rbp), %xmm5        # SL-uL

    movsd   RR(%rbp), %xmm1
    mulsd   URX(%rbp), %xmm1
    mulsd   %xmm4, %xmm1
    movsd   RL(%rbp), %xmm3
    mulsd   ULX(%rbp), %xmm3
    mulsd   %xmm5, %xmm3
    subsd   %xmm3, %xmm1
    addsd   PL(%rbp), %xmm1
    subsd   PR(%rbp), %xmm1

    movsd   RR(%rbp), %xmm6
    mulsd   %xmm4, %xmm6
    movsd   RL(%rbp), %xmm7
    mulsd   %xmm5, %xmm7
    subsd   %xmm7, %xmm6
    divsd   %xmm6, %xmm1
    movsd   %xmm1, QS(%rbp)

    movsd   %xmm5, NL(%rbp)
    movsd   %xmm4, NR(%rbp)
    movsd   SL(%rbp), %xmm0
    subsd   QS(%rbp), %xmm0
    movsd   %xmm0, DL(%rbp)
    movsd   SR(%rbp), %xmm0
    subsd   QS(%rbp), %xmm0
    movsd   %xmm0, DR(%rbp)

    movsd   QS(%rbp), %xmm0
    subsd   ULX(%rbp), %xmm0
    movsd   RL(%rbp), %xmm1
    mulsd   NL(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   PL(%rbp), %xmm1
    movsd   %xmm1, PSVAL(%rbp)

    movsd   QS(%rbp), %xmm0
    comisd  .LC_zero(%rip), %xmm0
    jae     .Lstar_left
    movsd   SR(%rbp), %xmm0
    comisd  .LC_zero(%rip), %xmm0
    jae     .Lstar_right
    jmp     .Lcopy_fr

.Lstar_left:
    leaq    UL(%rbp), %r8
    leaq    FL(%rbp), %r9
    movsd   SL(%rbp), %xmm0
    movsd   %xmm0, SSEL(%rbp)

    movsd   UL(%rbp), %xmm0
    mulsd   NL(%rbp), %xmm0
    divsd   DL(%rbp), %xmm0
    movsd   %xmm0, US(%rbp)
    mulsd   QS(%rbp), %xmm0
    movsd   %xmm0, US+8(%rbp)

    movsd   UL+16(%rbp), %xmm0
    mulsd   NL(%rbp), %xmm0
    divsd   DL(%rbp), %xmm0
    movsd   %xmm0, US+16(%rbp)
    movsd   UL+24(%rbp), %xmm0
    mulsd   NL(%rbp), %xmm0
    divsd   DL(%rbp), %xmm0
    movsd   %xmm0, US+24(%rbp)

    movsd   UL+32(%rbp), %xmm0
    mulsd   NL(%rbp), %xmm0
    divsd   DL(%rbp), %xmm0
    movsd   PSVAL(%rbp), %xmm1
    mulsd   QS(%rbp), %xmm1
    movsd   PL(%rbp), %xmm2
    mulsd   ULX(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    divsd   DL(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, US+32(%rbp)
    jmp     .Lstar_flux

.Lstar_right:
    leaq    UR(%rbp), %r8
    leaq    FR(%rbp), %r9
    movsd   SR(%rbp), %xmm0
    movsd   %xmm0, SSEL(%rbp)

    movsd   UR(%rbp), %xmm0
    mulsd   NR(%rbp), %xmm0
    divsd   DR(%rbp), %xmm0
    movsd   %xmm0, US(%rbp)
    mulsd   QS(%rbp), %xmm0
    movsd   %xmm0, US+8(%rbp)

    movsd   UR+16(%rbp), %xmm0
    mulsd   NR(%rbp), %xmm0
    divsd   DR(%rbp), %xmm0
    movsd   %xmm0, US+16(%rbp)
    movsd   UR+24(%rbp), %xmm0
    mulsd   NR(%rbp), %xmm0
    divsd   DR(%rbp), %xmm0
    movsd   %xmm0, US+24(%rbp)

    movsd   UR+32(%rbp), %xmm0
    mulsd   NR(%rbp), %xmm0
    divsd   DR(%rbp), %xmm0
    movsd   PSVAL(%rbp), %xmm1
    mulsd   QS(%rbp), %xmm1
    movsd   PR(%rbp), %xmm2
    mulsd   URX(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    divsd   DR(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, US+32(%rbp)

.Lstar_flux:
    xorl    %r10d, %r10d
    movq    FPTR(%rbp), %rdi
.Lstar_component_loop:
    movsd   US(%rbp,%r10,1), %xmm0
    subsd   0(%r8,%r10,1), %xmm0
    mulsd   SSEL(%rbp), %xmm0
    addsd   0(%r9,%r10,1), %xmm0
    movsd   %xmm0, 0(%rdi,%r10,1)
    addq    $8, %r10
    cmpq    $40, %r10
    jne     .Lstar_component_loop
    jmp     .Lriemann_done

.Lri_zero:
    xorpd   %xmm0, %xmm0
    movq    FPTR(%rbp), %rdi
    movsd   %xmm0, 0(%rdi)
    movsd   %xmm0, 8(%rdi)
    movsd   %xmm0, 16(%rdi)
    movsd   %xmm0, 24(%rdi)
    movsd   %xmm0, 32(%rdi)
    jmp     .Lriemann_done

.Lcopy_fl:
    leaq    FL(%rbp), %rsi
    jmp     .Lcopy_five
.Lcopy_fr:
    leaq    FR(%rbp), %rsi
.Lcopy_five:
    movq    FPTR(%rbp), %rdi
    movq    0(%rsi), %rax
    movq    %rax, 0(%rdi)
    movq    8(%rsi), %rax
    movq    %rax, 8(%rdi)
    movq    16(%rsi), %rax
    movq    %rax, 16(%rdi)
    movq    24(%rsi), %rax
    movq    %rax, 24(%rdi)
    movq    32(%rsi), %rax
    movq    %rax, 32(%rdi)

.Lriemann_done:
    # ------------------------------------------------------------------
    # Artificial viscosity, using the original primitive cell states.
    # r8 = a = cell c-1, r9 = b = cell c.
    # ------------------------------------------------------------------
    leaq    3(%r15), %rax
    imulq   $56, %rax, %rax
    leaq    (%r12,%rax), %r8
    leaq    56(%r8), %r9

    movsd   8(%r9), %xmm0
    subsd   8(%r8), %xmm0
    xorpd   .LC_sign(%rip), %xmm0   # d = -(b.u - a.u)
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      .Ld_positive
    xorpd   %xmm0, %xmm0
.Ld_positive:
    mulsd   ARG_CVISC(%rbp), %xmm0
    movsd   %xmm0, AVISC(%rbp)

    # Total energy density in cell a.
    movsd   8(%r8), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   16(%r8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%r8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   0(%r8), %xmm1
    mulsd   .LC_half(%rip), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   48(%r8), %xmm1
    movsd   %xmm1, EA(%rbp)

    # Total energy density in cell b.
    movsd   8(%r9), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   16(%r9), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%r9), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   0(%r9), %xmm1
    mulsd   .LC_half(%rip), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   48(%r9), %xmm1
    movsd   %xmm1, EB(%rbp)

    movq    FPTR(%rbp), %rdi

    # Mass.
    movsd   0(%r8), %xmm0
    subsd   0(%r9), %xmm0
    mulsd   AVISC(%rbp), %xmm0
    movsd   0(%rdi), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 0(%rdi)

    # X momentum.
    movsd   0(%r8), %xmm0
    mulsd   8(%r8), %xmm0
    movsd   0(%r9), %xmm1
    mulsd   8(%r9), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   AVISC(%rbp), %xmm0
    movsd   8(%rdi), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 8(%rdi)

    # Y momentum.
    movsd   0(%r8), %xmm0
    mulsd   16(%r8), %xmm0
    movsd   0(%r9), %xmm1
    mulsd   16(%r9), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   AVISC(%rbp), %xmm0
    movsd   16(%rdi), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 16(%rdi)

    # Z momentum.
    movsd   0(%r8), %xmm0
    mulsd   24(%r8), %xmm0
    movsd   0(%r9), %xmm1
    mulsd   24(%r9), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   AVISC(%rbp), %xmm0
    movsd   24(%rdi), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 24(%rdi)

    # Energy.
    movsd   EA(%rbp), %xmm0
    subsd   EB(%rbp), %xmm0
    mulsd   AVISC(%rbp), %xmm0
    movsd   32(%rdi), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 32(%rdi)

.Ladvance:
    # prevp = qp
    movq    QP(%rbp), %rax
    movq    %rax, PREVP(%rbp)
    movq    QP+8(%rbp), %rax
    movq    %rax, PREVP+8(%rbp)
    movq    QP+16(%rbp), %rax
    movq    %rax, PREVP+16(%rbp)
    movq    QP+24(%rbp), %rax
    movq    %rax, PREVP+24(%rbp)
    movq    QP+32(%rbp), %rax
    movq    %rax, PREVP+32(%rbp)
    movq    QP+40(%rbp), %rax
    movq    %rax, PREVP+40(%rbp)
    movq    QP+48(%rbp), %rax
    movq    %rax, PREVP+48(%rbp)

    incq    %r15
    cmpq    %rbx, %r15
    jle     .Lmain_loop

    addq    $904, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size spark_faceflux, .-spark_faceflux

    .section .rodata
    .p2align 4
.LC_abs:
    .quad   0x7fffffffffffffff, 0x7fffffffffffffff
.LC_sign:
    .quad   0x8000000000000000, 0x8000000000000000

    .p2align 3
.LC_zero:       .double 0.0
.LC_one:        .double 1.0
.LC_two:        .double 2.0
.LC_three:      .double 3.0
.LC_four:       .double 4.0
.LC_half:       .double 0.5
.LC_quarter:    .double 0.25
.LC_0_1:        .double 0.1
.LC_0_3:        .double 0.3
.LC_0_6:        .double 0.6
.LC_075:        .double 0.75
.LC_085:        .double 0.85
.LC_eps99:      .double 1.0e-99
.LC_eps36:      .double 1.0e-36
.LC_13_12:      .double 1.083333333333333333333333333333
.LC_2_6:        .double 0.333333333333333333333333333333
.LC_5_6:        .double 0.833333333333333333333333333333
.LC_11_6:       .double 1.833333333333333333333333333333
.LC_m1_6:       .double -0.166666666666666666666666666667
.LC_m7_6:       .double -1.166666666666666666666666666667

    .section .note.GNU-stack,"",@progbits
