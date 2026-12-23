    .text
    .p2align 4
    .globl ni_faceflux
    .type ni_faceflux, @function

    .equ L_TINY,       0
    .equ L_SMALLDENS,  8
    .equ L_SMALLPRES, 16
    .equ L_CVISC,     24
    .equ L_HYBRID,    32
    .equ L_FPTR,      40
    .equ L_HLL,       48
    .equ L_FLAT,      56

    .equ L_UL,        72
    .equ L_UR,       112
    .equ L_FL,       152
    .equ L_FR,       192
    .equ L_US,       232
    .equ L_UA,       272
    .equ L_UB,       312

    .equ L_QM,       352
    .equ L_QP,       408
    .equ L_PREVP,    464

    .equ L_S0,       520
    .equ L_S1,       528
    .equ L_S2,       536
    .equ L_S3,       544
    .equ L_S4,       552
    .equ L_CP1,      560
    .equ L_CP2,      568
    .equ L_CP3,      576
    .equ L_CM1,      584
    .equ L_CM2,      592
    .equ L_CM3,      600
    .equ L_B1,       608
    .equ L_B2,       616
    .equ L_B3,       624
    .equ L_TAU,      632
    .equ L_UM,       640
    .equ L_UP,       648
    .equ L_SL,       656
    .equ L_SR,       664
    .equ L_AL,       672
    .equ L_AR,       680
    .equ L_CONTACT,  688
    .equ L_PSTAR,    696
    .equ L_LM,       704
    .equ L_RM,       712
    .equ L_NU,       720
    .equ L_NUMER,    728
    .equ L_DENOM,    736
    .equ L_W1,       744
    .equ L_W2,       752
    .equ L_W3,       760
    .equ L_SUM,      768

ni_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $1024, %rsp

    movq    %rdi, %r13              /* n */
    movq    %rsi, %r12              /* q */
    movq    %rdx, %r14              /* shock */
    movq    %r8,  %r15              /* flux */
    movq    %rcx, L_HYBRID(%rsp)
    movsd   %xmm0, L_TINY(%rsp)
    movsd   %xmm1, L_SMALLDENS(%rsp)
    movsd   %xmm2, L_SMALLPRES(%rsp)
    movsd   %xmm3, L_CVISC(%rsp)

    movq    $-1, %rbx               /* c = -1 */

.Lcell_loop:
    /* r10 = &Q(c,0) */
    movq    %rbx, %rax
    addq    $3, %rax
    imulq   $56, %rax, %rax
    leaq    (%r12,%rax), %r10

    /* ---------------- flattening(q,c) ---------------- */

    /* dp = fabs(Q(c+1,PRES)-Q(c-1,PRES)) */
    movsd   88(%r10), %xmm0
    subsd   -24(%r10), %xmm0
    andpd   .Labsmask(%rip), %xmm0

    /* dp2 = fabs(Q(c+2,PRES)-Q(c-2,PRES)) */
    movsd   144(%r10), %xmm1
    subsd   -80(%r10), %xmm1
    andpd   .Labsmask(%rip), %xmm1

    movsd   .Lc1e99(%rip), %xmm2
    comisd  %xmm2, %xmm1
    ja      .Lff_dp2_done
    movapd  %xmm2, %xmm1
.Lff_dp2_done:
    /* xmm2 = b */
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2

    /* xmm3 = z */
    movapd  %xmm0, %xmm3
    movsd   40(%r10), %xmm4
    mulsd   32(%r10), %xmm4
    divsd   %xmm4, %xmm3

    /* a = (0.85-b)/0.10, clamped to [0,1] */
    movsd   .Lc085(%rip), %xmm4
    subsd   %xmm2, %xmm4
    divsd   .Lc010(%rip), %xmm4
    comisd  .Lcone(%rip), %xmm4
    jb      .Lff_a_top_done
    movsd   .Lcone(%rip), %xmm4
.Lff_a_top_done:
    xorpd   %xmm5, %xmm5
    comisd  %xmm5, %xmm4
    ja      .Lff_a_bottom_done
    xorpd   %xmm4, %xmm4
.Lff_a_bottom_done:

    movsd   .Lcone(%rip), %xmm5
    movsd   %xmm5, L_FLAT(%rsp)

    /* Test Q(c+1,VELX) < Q(c,VELX). */
    movsd   64(%r10), %xmm6
    comisd  8(%r10), %xmm6
    jae     .Lff_f_min

    /* fz = (0.75-z)/0.50, with only its upper clamp. */
    movsd   .Lc075(%rip), %xmm6
    subsd   %xmm3, %xmm6
    divsd   .Lc050(%rip), %xmm6
    comisd  .Lcone(%rip), %xmm6
    jb      .Lff_fz_done
    movsd   .Lcone(%rip), %xmm6
.Lff_fz_done:
    comisd  %xmm6, %xmm4
    ja      .Lff_use_a
    movsd   %xmm6, L_FLAT(%rsp)
    jmp     .Lff_f_min
.Lff_use_a:
    movsd   %xmm4, L_FLAT(%rsp)

.Lff_f_min:
    movsd   L_FLAT(%rsp), %xmm0
    comisd  .Lcone(%rip), %xmm0
    jb      .Lff_store_f
    movsd   .Lcone(%rip), %xmm0
.Lff_store_f:
    movsd   %xmm0, L_FLAT(%rsp)

    /* ---------------- reconstruct(q,c,f,...) ---------------- */

    xorl    %r11d, %r11d             /* byte offset 8*v */
.Lrecon_v_loop:
    movsd   -112(%r10,%r11), %xmm0
    movsd   %xmm0, L_S0(%rsp)
    movsd   -56(%r10,%r11), %xmm0
    movsd   %xmm0, L_S1(%rsp)
    movsd   0(%r10,%r11), %xmm0
    movsd   %xmm0, L_S2(%rsp)
    movsd   56(%r10,%r11), %xmm0
    movsd   %xmm0, L_S3(%rsp)
    movsd   112(%r10,%r11), %xmm0
    movsd   %xmm0, L_S4(%rsp)

    /* cp1 = (2*s0 - 7*s1 + 11*s2)/6 */
    movsd   L_S0(%rsp), %xmm0
    addsd   %xmm0, %xmm0
    movsd   L_S1(%rsp), %xmm1
    mulsd   .Lc7(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   L_S2(%rsp), %xmm1
    mulsd   .Lc11(%rip), %xmm1
    addsd   %xmm1, %xmm0
    divsd   .Lc6(%rip), %xmm0
    movsd   %xmm0, L_CP1(%rsp)

    /* cp2 = (-s1 + 5*s2 + 2*s3)/6 */
    xorpd   %xmm0, %xmm0
    subsd   L_S1(%rsp), %xmm0
    movsd   L_S2(%rsp), %xmm1
    mulsd   .Lc5(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   L_S3(%rsp), %xmm1
    addsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    divsd   .Lc6(%rip), %xmm0
    movsd   %xmm0, L_CP2(%rsp)

    /* cp3 = (2*s2 + 5*s3 - s4)/6 */
    movsd   L_S2(%rsp), %xmm0
    addsd   %xmm0, %xmm0
    movsd   L_S3(%rsp), %xmm1
    mulsd   .Lc5(%rip), %xmm1
    addsd   %xmm1, %xmm0
    subsd   L_S4(%rsp), %xmm0
    divsd   .Lc6(%rip), %xmm0
    movsd   %xmm0, L_CP3(%rsp)

    /* cm1 = (-s0 + 5*s1 + 2*s2)/6 */
    xorpd   %xmm0, %xmm0
    subsd   L_S0(%rsp), %xmm0
    movsd   L_S1(%rsp), %xmm1
    mulsd   .Lc5(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   L_S2(%rsp), %xmm1
    addsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    divsd   .Lc6(%rip), %xmm0
    movsd   %xmm0, L_CM1(%rsp)

    /* cm2 = (2*s1 + 5*s2 - s3)/6 */
    movsd   L_S1(%rsp), %xmm0
    addsd   %xmm0, %xmm0
    movsd   L_S2(%rsp), %xmm1
    mulsd   .Lc5(%rip), %xmm1
    addsd   %xmm1, %xmm0
    subsd   L_S3(%rsp), %xmm0
    divsd   .Lc6(%rip), %xmm0
    movsd   %xmm0, L_CM2(%rsp)

    /* cm3 = (11*s2 - 7*s3 + 2*s4)/6 */
    movsd   L_S2(%rsp), %xmm0
    mulsd   .Lc11(%rip), %xmm0
    movsd   L_S3(%rsp), %xmm1
    mulsd   .Lc7(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   L_S4(%rsp), %xmm1
    addsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    divsd   .Lc6(%rip), %xmm0
    movsd   %xmm0, L_CM3(%rsp)

    /* b1: t=s0-2*s1+s2, u=s0-4*s1+3*s2 */
    movsd   L_S0(%rsp), %xmm0
    movsd   L_S1(%rsp), %xmm1
    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    addsd   L_S2(%rsp), %xmm0

    movsd   L_S0(%rsp), %xmm2
    movsd   L_S1(%rsp), %xmm3
    mulsd   .Lc4(%rip), %xmm3
    subsd   %xmm3, %xmm2
    movsd   L_S2(%rsp), %xmm3
    mulsd   .Lc3(%rip), %xmm3
    addsd   %xmm3, %xmm2

    mulsd   %xmm0, %xmm0
    mulsd   .Lc13_12(%rip), %xmm0
    mulsd   %xmm2, %xmm2
    mulsd   .Lc025(%rip), %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, L_B1(%rsp)

    /* b2: t=s1-2*s2+s3, u=s1-s3 */
    movsd   L_S1(%rsp), %xmm0
    movsd   L_S2(%rsp), %xmm1
    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    addsd   L_S3(%rsp), %xmm0

    movsd   L_S1(%rsp), %xmm2
    subsd   L_S3(%rsp), %xmm2

    mulsd   %xmm0, %xmm0
    mulsd   .Lc13_12(%rip), %xmm0
    mulsd   %xmm2, %xmm2
    mulsd   .Lc025(%rip), %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, L_B2(%rsp)

    /* b3: t=s2-2*s3+s4, u=3*s2-4*s3+s4 */
    movsd   L_S2(%rsp), %xmm0
    movsd   L_S3(%rsp), %xmm1
    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    addsd   L_S4(%rsp), %xmm0

    movsd   L_S2(%rsp), %xmm2
    mulsd   .Lc3(%rip), %xmm2
    movsd   L_S3(%rsp), %xmm3
    mulsd   .Lc4(%rip), %xmm3
    subsd   %xmm3, %xmm2
    addsd   L_S4(%rsp), %xmm2

    mulsd   %xmm0, %xmm0
    mulsd   .Lc13_12(%rip), %xmm0
    mulsd   %xmm2, %xmm2
    mulsd   .Lc025(%rip), %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, L_B3(%rsp)

    /* tau = fabs(b1-b3), retained in xmm7. */
    movsd   L_B1(%rsp), %xmm0
    subsd   L_B3(%rsp), %xmm0
    andpd   .Labsmask(%rip), %xmm0
    movsd   %xmm0, L_TAU(%rsp)
    movapd  %xmm0, %xmm7

    movsd   L_B1(%rsp), %xmm0
    addsd   .Lc1e36(%rip), %xmm0
    movapd  %xmm7, %xmm1
    divsd   %xmm0, %xmm1
    addsd   .Lcone(%rip), %xmm1
    movsd   %xmm1, L_B1(%rsp)

    movsd   L_B2(%rsp), %xmm0
    addsd   .Lc1e36(%rip), %xmm0
    movapd  %xmm7, %xmm1
    divsd   %xmm0, %xmm1
    addsd   .Lcone(%rip), %xmm1
    movsd   %xmm1, L_B2(%rsp)

    movsd   L_B3(%rsp), %xmm0
    addsd   .Lc1e36(%rip), %xmm0
    movapd  %xmm7, %xmm1
    divsd   %xmm0, %xmm1
    addsd   .Lcone(%rip), %xmm1
    movsd   %xmm1, L_B3(%rsp)

    /* up weights: 0.1, 0.6, 0.3 */
    movsd   L_B1(%rsp), %xmm0
    mulsd   .Lc01(%rip), %xmm0
    movsd   %xmm0, L_W1(%rsp)
    movsd   L_B2(%rsp), %xmm0
    mulsd   .Lc06(%rip), %xmm0
    movsd   %xmm0, L_W2(%rsp)
    movsd   L_B3(%rsp), %xmm0
    mulsd   .Lc03(%rip), %xmm0
    movsd   %xmm0, L_W3(%rsp)

    movsd   L_W1(%rsp), %xmm0
    addsd   L_W2(%rsp), %xmm0
    addsd   L_W3(%rsp), %xmm0
    movsd   %xmm0, L_SUM(%rsp)

    movsd   L_W1(%rsp), %xmm0
    divsd   L_SUM(%rsp), %xmm0
    mulsd   L_CP1(%rsp), %xmm0
    movsd   L_W2(%rsp), %xmm1
    divsd   L_SUM(%rsp), %xmm1
    mulsd   L_CP2(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   L_W3(%rsp), %xmm1
    divsd   L_SUM(%rsp), %xmm1
    mulsd   L_CP3(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, L_UP(%rsp)

    /* um weights: 0.3, 0.6, 0.1 */
    movsd   L_B1(%rsp), %xmm0
    mulsd   .Lc03(%rip), %xmm0
    movsd   %xmm0, L_W1(%rsp)
    movsd   L_B2(%rsp), %xmm0
    mulsd   .Lc06(%rip), %xmm0
    movsd   %xmm0, L_W2(%rsp)
    movsd   L_B3(%rsp), %xmm0
    mulsd   .Lc01(%rip), %xmm0
    movsd   %xmm0, L_W3(%rsp)

    movsd   L_W1(%rsp), %xmm0
    addsd   L_W2(%rsp), %xmm0
    addsd   L_W3(%rsp), %xmm0
    movsd   %xmm0, L_SUM(%rsp)

    movsd   L_W1(%rsp), %xmm0
    divsd   L_SUM(%rsp), %xmm0
    mulsd   L_CM1(%rsp), %xmm0
    movsd   L_W2(%rsp), %xmm1
    divsd   L_SUM(%rsp), %xmm1
    mulsd   L_CM2(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   L_W3(%rsp), %xmm1
    divsd   L_SUM(%rsp), %xmm1
    mulsd   L_CM3(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, L_UM(%rsp)

    /* Flatten both reconstructed states toward s2. */
    movsd   L_FLAT(%rsp), %xmm0       /* f */
    movsd   .Lcone(%rip), %xmm1
    subsd   %xmm0, %xmm1              /* 1-f */

    movapd  %xmm0, %xmm2
    mulsd   L_UM(%rsp), %xmm2
    movapd  %xmm1, %xmm3
    mulsd   L_S2(%rsp), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, L_UM(%rsp)

    mulsd   L_UP(%rsp), %xmm0
    mulsd   L_S2(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, L_UP(%rsp)

    /* Monotonicity test. */
    movsd   L_UP(%rsp), %xmm0
    subsd   L_S2(%rsp), %xmm0
    movsd   L_S2(%rsp), %xmm1
    subsd   L_UM(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      .Lrecon_values_ready

    movsd   L_S2(%rsp), %xmm0
    movsd   %xmm0, L_UM(%rsp)
    movsd   %xmm0, L_UP(%rsp)

.Lrecon_values_ready:
    movsd   L_UM(%rsp), %xmm0
    movsd   %xmm0, L_QM(%rsp,%r11)
    movsd   L_UP(%rsp), %xmm0
    movsd   %xmm0, L_QP(%rsp,%r11)

    addq    $8, %r11
    cmpq    $56, %r11
    jne     .Lrecon_v_loop

    /* Density and pressure floors. */
    movsd   L_QM+0(%rsp), %xmm0
    comisd  L_SMALLDENS(%rsp), %xmm0
    jae     .Lqm_density_done
    movsd   L_SMALLDENS(%rsp), %xmm0
    movsd   %xmm0, L_QM+0(%rsp)
.Lqm_density_done:
    movsd   L_QM+32(%rsp), %xmm0
    comisd  L_SMALLPRES(%rsp), %xmm0
    jae     .Lqm_pressure_done
    movsd   L_SMALLPRES(%rsp), %xmm0
    movsd   %xmm0, L_QM+32(%rsp)
.Lqm_pressure_done:
    movsd   L_QP+0(%rsp), %xmm0
    comisd  L_SMALLDENS(%rsp), %xmm0
    jae     .Lqp_density_done
    movsd   L_SMALLDENS(%rsp), %xmm0
    movsd   %xmm0, L_QP+0(%rsp)
.Lqp_density_done:
    movsd   L_QP+32(%rsp), %xmm0
    comisd  L_SMALLPRES(%rsp), %xmm0
    jae     .Lqp_pressure_done
    movsd   L_SMALLPRES(%rsp), %xmm0
    movsd   %xmm0, L_QP+32(%rsp)
.Lqp_pressure_done:

    testq   %rbx, %rbx
    jns     .Lhave_face
    jmp     .Ladvance

.Lhave_face:
    /* F = flux + 5*c */
    movq    %rbx, %rax
    imulq   $40, %rax, %rax
    leaq    (%r15,%rax), %r8
    movq    %r8, L_FPTR(%rsp)

    /* hll = hybrid && (shock[c] || shock[c+1]) */
    movq    $0, L_HLL(%rsp)
    cmpq    $0, L_HYBRID(%rsp)
    je      .Lhll_flag_done
    movq    (%r14,%rbx,8), %rax
    testq   %rax, %rax
    jne     .Lhll_flag_set
    movq    8(%r14,%rbx,8), %rax
    testq   %rax, %rax
    je      .Lhll_flag_done
.Lhll_flag_set:
    movq    $1, L_HLL(%rsp)
.Lhll_flag_done:

    /* m = min(L density, R density, L pressure, R pressure) */
    movsd   L_PREVP+0(%rsp), %xmm0
    comisd  L_QM+0(%rsp), %xmm0
    jb      .Lm_density_done
    movsd   L_QM+0(%rsp), %xmm0
.Lm_density_done:
    comisd  L_PREVP+32(%rsp), %xmm0
    jb      .Lm_lpressure_done
    movsd   L_PREVP+32(%rsp), %xmm0
.Lm_lpressure_done:
    comisd  L_QM+32(%rsp), %xmm0
    jb      .Lm_rpressure_done
    movsd   L_QM+32(%rsp), %xmm0
.Lm_rpressure_done:
    comisd  L_TINY(%rsp), %xmm0
    jae     .Lriemann_nonzero

    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%r8)
    movsd   %xmm0, 8(%r8)
    movsd   %xmm0, 16(%r8)
    movsd   %xmm0, 24(%r8)
    movsd   %xmm0, 32(%r8)
    jmp     .Lviscosity

.Lriemann_nonzero:
    /* Sound speeds. */
    movsd   L_PREVP+40(%rsp), %xmm0
    mulsd   L_PREVP+32(%rsp), %xmm0
    divsd   L_PREVP+0(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, L_AL(%rsp)

    movsd   L_QM+40(%rsp), %xmm0
    mulsd   L_QM+32(%rsp), %xmm0
    divsd   L_QM+0(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, L_AR(%rsp)

    /* sl = min(L.VELX-al, R.VELX-ar) */
    movsd   L_PREVP+8(%rsp), %xmm0
    subsd   L_AL(%rsp), %xmm0
    movsd   L_QM+8(%rsp), %xmm1
    subsd   L_AR(%rsp), %xmm1
    comisd  %xmm1, %xmm0
    jb      .Lsl_done
    movapd  %xmm1, %xmm0
.Lsl_done:
    movsd   %xmm0, L_SL(%rsp)

    /* sr = max(L.VELX+al, R.VELX+ar) */
    movsd   L_PREVP+8(%rsp), %xmm0
    addsd   L_AL(%rsp), %xmm0
    movsd   L_QM+8(%rsp), %xmm1
    addsd   L_AR(%rsp), %xmm1
    comisd  %xmm1, %xmm0
    ja      .Lsr_done
    movapd  %xmm1, %xmm0
.Lsr_done:
    movsd   %xmm0, L_SR(%rsp)

    /* cons(L,ul) */
    movsd   L_PREVP+0(%rsp), %xmm0
    movsd   %xmm0, L_UL+0(%rsp)
    movsd   L_PREVP+0(%rsp), %xmm0
    mulsd   L_PREVP+8(%rsp), %xmm0
    movsd   %xmm0, L_UL+8(%rsp)
    movsd   L_PREVP+0(%rsp), %xmm0
    mulsd   L_PREVP+16(%rsp), %xmm0
    movsd   %xmm0, L_UL+16(%rsp)
    movsd   L_PREVP+0(%rsp), %xmm0
    mulsd   L_PREVP+24(%rsp), %xmm0
    movsd   %xmm0, L_UL+24(%rsp)

    movsd   L_PREVP+8(%rsp), %xmm0
    mulsd   L_PREVP+8(%rsp), %xmm0
    movsd   L_PREVP+16(%rsp), %xmm1
    mulsd   L_PREVP+16(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   L_PREVP+24(%rsp), %xmm1
    mulsd   L_PREVP+24(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   .Lc05(%rip), %xmm1
    mulsd   L_PREVP+0(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   L_PREVP+48(%rsp), %xmm1
    movsd   %xmm1, L_UL+32(%rsp)

    /* cons(R,ur) */
    movsd   L_QM+0(%rsp), %xmm0
    movsd   %xmm0, L_UR+0(%rsp)
    movsd   L_QM+0(%rsp), %xmm0
    mulsd   L_QM+8(%rsp), %xmm0
    movsd   %xmm0, L_UR+8(%rsp)
    movsd   L_QM+0(%rsp), %xmm0
    mulsd   L_QM+16(%rsp), %xmm0
    movsd   %xmm0, L_UR+16(%rsp)
    movsd   L_QM+0(%rsp), %xmm0
    mulsd   L_QM+24(%rsp), %xmm0
    movsd   %xmm0, L_UR+24(%rsp)

    movsd   L_QM+8(%rsp), %xmm0
    mulsd   L_QM+8(%rsp), %xmm0
    movsd   L_QM+16(%rsp), %xmm1
    mulsd   L_QM+16(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   L_QM+24(%rsp), %xmm1
    mulsd   L_QM+24(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   .Lc05(%rip), %xmm1
    mulsd   L_QM+0(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   L_QM+48(%rsp), %xmm1
    movsd   %xmm1, L_UR+32(%rsp)

    /* phys(L,ul,fl) */
    movsd   L_UL+0(%rsp), %xmm0
    mulsd   L_PREVP+8(%rsp), %xmm0
    movsd   %xmm0, L_FL+0(%rsp)
    movsd   L_UL+8(%rsp), %xmm0
    mulsd   L_PREVP+8(%rsp), %xmm0
    addsd   L_PREVP+32(%rsp), %xmm0
    movsd   %xmm0, L_FL+8(%rsp)
    movsd   L_UL+16(%rsp), %xmm0
    mulsd   L_PREVP+8(%rsp), %xmm0
    movsd   %xmm0, L_FL+16(%rsp)
    movsd   L_UL+24(%rsp), %xmm0
    mulsd   L_PREVP+8(%rsp), %xmm0
    movsd   %xmm0, L_FL+24(%rsp)
    movsd   L_UL+32(%rsp), %xmm0
    addsd   L_PREVP+32(%rsp), %xmm0
    mulsd   L_PREVP+8(%rsp), %xmm0
    movsd   %xmm0, L_FL+32(%rsp)

    /* phys(R,ur,fr) */
    movsd   L_UR+0(%rsp), %xmm0
    mulsd   L_QM+8(%rsp), %xmm0
    movsd   %xmm0, L_FR+0(%rsp)
    movsd   L_UR+8(%rsp), %xmm0
    mulsd   L_QM+8(%rsp), %xmm0
    addsd   L_QM+32(%rsp), %xmm0
    movsd   %xmm0, L_FR+8(%rsp)
    movsd   L_UR+16(%rsp), %xmm0
    mulsd   L_QM+8(%rsp), %xmm0
    movsd   %xmm0, L_FR+16(%rsp)
    movsd   L_UR+24(%rsp), %xmm0
    mulsd   L_QM+8(%rsp), %xmm0
    movsd   %xmm0, L_FR+24(%rsp)
    movsd   L_UR+32(%rsp), %xmm0
    addsd   L_QM+32(%rsp), %xmm0
    mulsd   L_QM+8(%rsp), %xmm0
    movsd   %xmm0, L_FR+32(%rsp)

    cmpq    $0, L_HLL(%rsp)
    jne     .Lhll_branch

    /* HLLC outer wave tests. */
    movsd   L_SL(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jae     .Lcopy_fl
    movsd   L_SR(%rsp), %xmm0
    comisd  %xmm1, %xmm0
    jb      .Lcopy_fr
    jmp     .Lhllc_start

.Lhll_branch:
    movsd   L_SL(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      .Lcopy_fl
    movsd   L_SR(%rsp), %xmm0
    comisd  %xmm1, %xmm0
    jb      .Lcopy_fr

    /* HLL flux. */
    xorl    %r11d, %r11d
.Lhll_flux_loop:
    movsd   L_SR(%rsp), %xmm0
    mulsd   L_FL(%rsp,%r11), %xmm0
    movsd   L_SL(%rsp), %xmm1
    mulsd   L_FR(%rsp,%r11), %xmm1
    subsd   %xmm1, %xmm0

    movsd   L_SR(%rsp), %xmm1
    mulsd   L_SL(%rsp), %xmm1
    movsd   L_UR(%rsp,%r11), %xmm2
    subsd   L_UL(%rsp,%r11), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    movsd   L_SR(%rsp), %xmm1
    subsd   L_SL(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, (%r8,%r11)

    addq    $8, %r11
    cmpq    $40, %r11
    jne     .Lhll_flux_loop
    jmp     .Lviscosity

.Lcopy_fl:
    xorl    %r11d, %r11d
.Lcopy_fl_loop:
    movsd   L_FL(%rsp,%r11), %xmm0
    movsd   %xmm0, (%r8,%r11)
    addq    $8, %r11
    cmpq    $40, %r11
    jne     .Lcopy_fl_loop
    jmp     .Lviscosity

.Lcopy_fr:
    xorl    %r11d, %r11d
.Lcopy_fr_loop:
    movsd   L_FR(%rsp,%r11), %xmm0
    movsd   %xmm0, (%r8,%r11)
    addq    $8, %r11
    cmpq    $40, %r11
    jne     .Lcopy_fr_loop
    jmp     .Lviscosity

.Lhllc_start:
    /* lm = L.density*(sl-L.vx) */
    movsd   L_SL(%rsp), %xmm0
    subsd   L_PREVP+8(%rsp), %xmm0
    mulsd   L_PREVP+0(%rsp), %xmm0
    movsd   %xmm0, L_LM(%rsp)

    /* rm = R.density*(sr-R.vx) */
    movsd   L_SR(%rsp), %xmm0
    subsd   L_QM+8(%rsp), %xmm0
    mulsd   L_QM+0(%rsp), %xmm0
    movsd   %xmm0, L_RM(%rsp)

    /* contact */
    movsd   L_RM(%rsp), %xmm0
    mulsd   L_QM+8(%rsp), %xmm0
    movsd   L_LM(%rsp), %xmm1
    mulsd   L_PREVP+8(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    addsd   L_PREVP+32(%rsp), %xmm0
    subsd   L_QM+32(%rsp), %xmm0
    movsd   L_RM(%rsp), %xmm1
    subsd   L_LM(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, L_CONTACT(%rsp)

    /* pstar */
    movsd   L_CONTACT(%rsp), %xmm0
    subsd   L_PREVP+8(%rsp), %xmm0
    mulsd   L_LM(%rsp), %xmm0
    addsd   L_PREVP+32(%rsp), %xmm0
    movsd   %xmm0, L_PSTAR(%rsp)

    movsd   L_CONTACT(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jb      .Lstar_right

    /* star(L,ul,sl,contact,pstar,us) */
    movsd   L_SL(%rsp), %xmm0
    subsd   L_PREVP+8(%rsp), %xmm0
    movsd   %xmm0, L_NUMER(%rsp)
    movsd   L_SL(%rsp), %xmm0
    subsd   L_CONTACT(%rsp), %xmm0
    movsd   %xmm0, L_DENOM(%rsp)

    movsd   L_PREVP+0(%rsp), %xmm0
    mulsd   L_NUMER(%rsp), %xmm0
    divsd   L_DENOM(%rsp), %xmm0
    movsd   %xmm0, L_US+0(%rsp)

    movsd   L_UL+16(%rsp), %xmm0
    mulsd   L_NUMER(%rsp), %xmm0
    divsd   L_DENOM(%rsp), %xmm0
    movsd   %xmm0, L_US+16(%rsp)

    movsd   L_UL+24(%rsp), %xmm0
    mulsd   L_NUMER(%rsp), %xmm0
    divsd   L_DENOM(%rsp), %xmm0
    movsd   %xmm0, L_US+24(%rsp)

    movsd   L_US+0(%rsp), %xmm0
    mulsd   L_CONTACT(%rsp), %xmm0
    movsd   %xmm0, L_US+8(%rsp)

    movsd   L_UL+32(%rsp), %xmm0
    mulsd   L_NUMER(%rsp), %xmm0
    movsd   L_PSTAR(%rsp), %xmm1
    mulsd   L_CONTACT(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   L_PREVP+32(%rsp), %xmm1
    mulsd   L_PREVP+8(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    divsd   L_DENOM(%rsp), %xmm0
    movsd   %xmm0, L_US+32(%rsp)

    xorl    %r11d, %r11d
.Lleft_star_flux_loop:
    movsd   L_US(%rsp,%r11), %xmm0
    subsd   L_UL(%rsp,%r11), %xmm0
    mulsd   L_SL(%rsp), %xmm0
    addsd   L_FL(%rsp,%r11), %xmm0
    movsd   %xmm0, (%r8,%r11)
    addq    $8, %r11
    cmpq    $40, %r11
    jne     .Lleft_star_flux_loop
    jmp     .Lviscosity

.Lstar_right:
    /* star(R,ur,sr,contact,pstar,us) */
    movsd   L_SR(%rsp), %xmm0
    subsd   L_QM+8(%rsp), %xmm0
    movsd   %xmm0, L_NUMER(%rsp)
    movsd   L_SR(%rsp), %xmm0
    subsd   L_CONTACT(%rsp), %xmm0
    movsd   %xmm0, L_DENOM(%rsp)

    movsd   L_QM+0(%rsp), %xmm0
    mulsd   L_NUMER(%rsp), %xmm0
    divsd   L_DENOM(%rsp), %xmm0
    movsd   %xmm0, L_US+0(%rsp)

    movsd   L_UR+16(%rsp), %xmm0
    mulsd   L_NUMER(%rsp), %xmm0
    divsd   L_DENOM(%rsp), %xmm0
    movsd   %xmm0, L_US+16(%rsp)

    movsd   L_UR+24(%rsp), %xmm0
    mulsd   L_NUMER(%rsp), %xmm0
    divsd   L_DENOM(%rsp), %xmm0
    movsd   %xmm0, L_US+24(%rsp)

    movsd   L_US+0(%rsp), %xmm0
    mulsd   L_CONTACT(%rsp), %xmm0
    movsd   %xmm0, L_US+8(%rsp)

    movsd   L_UR+32(%rsp), %xmm0
    mulsd   L_NUMER(%rsp), %xmm0
    movsd   L_PSTAR(%rsp), %xmm1
    mulsd   L_CONTACT(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   L_QM+32(%rsp), %xmm1
    mulsd   L_QM+8(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    divsd   L_DENOM(%rsp), %xmm0
    movsd   %xmm0, L_US+32(%rsp)

    xorl    %r11d, %r11d
.Lright_star_flux_loop:
    movsd   L_US(%rsp,%r11), %xmm0
    subsd   L_UR(%rsp,%r11), %xmm0
    mulsd   L_SR(%rsp), %xmm0
    addsd   L_FR(%rsp,%r11), %xmm0
    movsd   %xmm0, (%r8,%r11)
    addq    $8, %r11
    cmpq    $40, %r11
    jne     .Lright_star_flux_loop

.Lviscosity:
    movsd   L_CVISC(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je      .Ladvance

    /* r10 = &Q(c,0); cell c-1 is at r10-56. */
    movq    %rbx, %rax
    addq    $3, %rax
    imulq   $56, %rax, %rax
    leaq    (%r12,%rax), %r10

    movsd   -48(%r10), %xmm0
    subsd   8(%r10), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      .Lvisc_positive_d
    xorpd   %xmm0, %xmm0
    jmp     .Lvisc_store_nu
.Lvisc_positive_d:
    mulsd   L_CVISC(%rsp), %xmm0
.Lvisc_store_nu:
    movsd   %xmm0, L_NU(%rsp)

    /* cons(a,ua), where a = &Q(c-1,0). */
    movsd   -56(%r10), %xmm0
    movsd   %xmm0, L_UA+0(%rsp)
    movsd   -56(%r10), %xmm0
    mulsd   -48(%r10), %xmm0
    movsd   %xmm0, L_UA+8(%rsp)
    movsd   -56(%r10), %xmm0
    mulsd   -40(%r10), %xmm0
    movsd   %xmm0, L_UA+16(%rsp)
    movsd   -56(%r10), %xmm0
    mulsd   -32(%r10), %xmm0
    movsd   %xmm0, L_UA+24(%rsp)

    movsd   -48(%r10), %xmm0
    mulsd   -48(%r10), %xmm0
    movsd   -40(%r10), %xmm1
    mulsd   -40(%r10), %xmm1
    addsd   %xmm1, %xmm0
    movsd   -32(%r10), %xmm1
    mulsd   -32(%r10), %xmm1
    addsd   %xmm1, %xmm0
    movsd   .Lc05(%rip), %xmm1
    mulsd   -56(%r10), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   -8(%r10), %xmm1
    movsd   %xmm1, L_UA+32(%rsp)

    /* cons(b,ub), where b = &Q(c,0). */
    movsd   0(%r10), %xmm0
    movsd   %xmm0, L_UB+0(%rsp)
    movsd   0(%r10), %xmm0
    mulsd   8(%r10), %xmm0
    movsd   %xmm0, L_UB+8(%rsp)
    movsd   0(%r10), %xmm0
    mulsd   16(%r10), %xmm0
    movsd   %xmm0, L_UB+16(%rsp)
    movsd   0(%r10), %xmm0
    mulsd   24(%r10), %xmm0
    movsd   %xmm0, L_UB+24(%rsp)

    movsd   8(%r10), %xmm0
    mulsd   8(%r10), %xmm0
    movsd   16(%r10), %xmm1
    mulsd   16(%r10), %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%r10), %xmm1
    mulsd   24(%r10), %xmm1
    addsd   %xmm1, %xmm0
    movsd   .Lc05(%rip), %xmm1
    mulsd   0(%r10), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   48(%r10), %xmm1
    movsd   %xmm1, L_UB+32(%rsp)

    movq    L_FPTR(%rsp), %r8
    xorl    %r11d, %r11d
.Lvisc_flux_loop:
    movsd   L_UA(%rsp,%r11), %xmm0
    subsd   L_UB(%rsp,%r11), %xmm0
    mulsd   L_NU(%rsp), %xmm0
    addsd   (%r8,%r11), %xmm0
    movsd   %xmm0, (%r8,%r11)
    addq    $8, %r11
    cmpq    $40, %r11
    jne     .Lvisc_flux_loop

.Ladvance:
    /* prevp = qp */
    xorl    %r11d, %r11d
.Lprevp_copy_loop:
    movsd   L_QP(%rsp,%r11), %xmm0
    movsd   %xmm0, L_PREVP(%rsp,%r11)
    addq    $8, %r11
    cmpq    $56, %r11
    jne     .Lprevp_copy_loop

    incq    %rbx
    cmpq    %r13, %rbx
    jle     .Lcell_loop

    addq    $1024, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size ni_faceflux, .-ni_faceflux

    .section .rodata
    .p2align 4
.Labsmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff

    .p2align 3
.Lcone:     .double 1.0
.Lc3:       .double 3.0
.Lc4:       .double 4.0
.Lc5:       .double 5.0
.Lc6:       .double 6.0
.Lc7:       .double 7.0
.Lc11:      .double 11.0
.Lc05:      .double 0.5
.Lc025:     .double 0.25
.Lc13_12:   .double 1.0833333333333333333333333333333333
.Lc01:      .double 0.1
.Lc03:      .double 0.3
.Lc06:      .double 0.6
.Lc085:     .double 0.85
.Lc075:     .double 0.75
.Lc010:     .double 0.10
.Lc050:     .double 0.50
.Lc1e99:    .double 1e-99
.Lc1e36:    .double 1e-36

    .section .note.GNU-stack,"",@progbits
