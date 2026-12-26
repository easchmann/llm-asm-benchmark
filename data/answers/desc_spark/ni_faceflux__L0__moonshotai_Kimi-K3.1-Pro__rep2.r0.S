    .section .rodata
    .p2align 4
.Labs_mask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff

    .p2align 3
.Lc_one:         .double 1.0
.Lc_two:         .double 2.0
.Lc_three:       .double 3.0
.Lc_four:        .double 4.0
.Lc_five:        .double 5.0
.Lc_six:         .double 6.0
.Lc_seven:       .double 7.0
.Lc_eleven:      .double 11.0
.Lc_half:        .double 0.5
.Lc_quarter:     .double 0.25
.Lc_13_12:       .double 1.083333333333333333333333333333
.Lc_01:          .double 0.1
.Lc_06:          .double 0.6
.Lc_03:          .double 0.3
.Lc_085:         .double 0.85
.Lc_075:         .double 0.75
.Lc_eps_dp2:     .double 1e-99
.Lc_eps_beta:    .double 1e-36

    .equ L_PREVP,       0
    .equ L_QM,         56
    .equ L_QP,        112
    .equ L_UL,        168
    .equ L_UR,        208
    .equ L_FL,        248
    .equ L_FR,        288
    .equ L_US,        328
    .equ L_FLAT,      368
    .equ L_SMALLDENS, 376
    .equ L_SMALLPRES, 384
    .equ L_TINY,      392
    .equ L_CVISC,     400
    .equ L_S0,        408
    .equ L_S1,        416
    .equ L_S2,        424
    .equ L_S3,        432
    .equ L_S4,        440
    .equ L_CP1,       448
    .equ L_CP2,       456
    .equ L_CP3,       464
    .equ L_CM1,       472
    .equ L_CM2,       480
    .equ L_CM3,       488
    .equ L_B1,        496
    .equ L_B2,        504
    .equ L_B3,        512
    .equ L_TAU,       520
    .equ L_W1,        528
    .equ L_W2,        536
    .equ L_W3,        544
    .equ L_SUM,       552
    .equ L_UP,        560
    .equ L_UM,        568
    .equ L_OMF,       576
    .equ L_SL,        584
    .equ L_SR,        592
    .equ L_LM,        600
    .equ L_RM,        608
    .equ L_CONTACT,   616
    .equ L_PSTAR,     624
    .equ L_NUMER,     632
    .equ L_DENOM,     640
    .equ L_AL,        648
    .equ L_AR,        656
    .equ L_BOUND,     664
    .equ L_NU,        672

    # Convert primitive variables at \qr to conserved variables at \ur.
    .macro CONS qr, ur
    movsd   0(\qr), %xmm0
    movsd   %xmm0, 0(\ur)

    movsd   8(\qr), %xmm1
    movsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, 8(\ur)

    movsd   16(\qr), %xmm3
    movsd   %xmm0, %xmm2
    mulsd   %xmm3, %xmm2
    movsd   %xmm2, 16(\ur)

    movsd   24(\qr), %xmm4
    movsd   %xmm0, %xmm2
    mulsd   %xmm4, %xmm2
    movsd   %xmm2, 24(\ur)

    mulsd   %xmm1, %xmm1
    mulsd   %xmm3, %xmm3
    mulsd   %xmm4, %xmm4
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    movsd   .Lc_half(%rip), %xmm5
    mulsd   %xmm0, %xmm5
    mulsd   %xmm1, %xmm5
    addsd   48(\qr), %xmm5
    movsd   %xmm5, 32(\ur)
    .endm

    # Physical flux from primitive state \qr and conserved state \ur.
    .macro PHYS qr, ur, fr
    movsd   8(\qr), %xmm0

    movsd   0(\ur), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 0(\fr)

    movsd   8(\ur), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   32(\qr), %xmm1
    movsd   %xmm1, 8(\fr)

    movsd   16(\ur), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 16(\fr)

    movsd   24(\ur), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 24(\fr)

    movsd   32(\ur), %xmm1
    addsd   32(\qr), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 32(\fr)
    .endm

    .text
    .globl ni_faceflux
    .type ni_faceflux, @function
ni_faceflux:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $768, %rsp

    movq    %rdi, %r14              # n
    movq    %rsi, %r12              # q
    movq    %rdx, %r15              # shock
    movq    %rcx, %rbp              # hybrid
    movq    %r8,  %r13              # flux

    movsd   %xmm0, L_TINY(%rsp)
    movsd   %xmm1, L_SMALLDENS(%rsp)
    movsd   %xmm2, L_SMALLPRES(%rsp)
    movsd   %xmm3, L_CVISC(%rsp)

    movq    $-1, %rbx               # c

.Louter_loop:
    # r11 = &Q(c,0)
    movq    %rbx, %rax
    imulq   $56, %rax, %rax
    leaq    168(%r12,%rax), %r11

    # flattening(q,c)
    movsd   88(%r11), %xmm0         # Q(c+1,PRES)
    subsd   -24(%r11), %xmm0        # Q(c-1,PRES)
    andpd   .Labs_mask(%rip), %xmm0

    movsd   144(%r11), %xmm1        # Q(c+2,PRES)
    subsd   -80(%r11), %xmm1        # Q(c-2,PRES)
    andpd   .Labs_mask(%rip), %xmm1
    maxsd   .Lc_eps_dp2(%rip), %xmm1

    movsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2            # b

    movsd   40(%r11), %xmm3         # gamma
    mulsd   32(%r11), %xmm3         # gamma * pressure
    movsd   %xmm0, %xmm4
    divsd   %xmm3, %xmm4            # z

    movsd   .Lc_085(%rip), %xmm5
    subsd   %xmm2, %xmm5
    divsd   .Lc_01(%rip), %xmm5
    minsd   .Lc_one(%rip), %xmm5
    xorpd   %xmm6, %xmm6
    maxsd   %xmm6, %xmm5            # a

    movsd   .Lc_one(%rip), %xmm6    # default f = 1
    movsd   64(%r11), %xmm0         # Q(c+1,VELX)
    ucomisd 8(%r11), %xmm0          # compare with Q(c,VELX)
    jp      .Lflat_store
    jae     .Lflat_store

    movsd   .Lc_075(%rip), %xmm6
    subsd   %xmm4, %xmm6
    divsd   .Lc_half(%rip), %xmm6
    minsd   .Lc_one(%rip), %xmm6    # fz
    maxsd   %xmm5, %xmm6            # max(a,fz)
    minsd   .Lc_one(%rip), %xmm6

.Lflat_store:
    movsd   %xmm6, L_FLAT(%rsp)

    # reconstruct(q,c,f,...,qm,qp), variable loop
    xorl    %r9d, %r9d

.Lreconstruct_loop:
    movsd   -112(%r11,%r9,8), %xmm0
    movsd   %xmm0, L_S0(%rsp)
    movsd   -56(%r11,%r9,8), %xmm0
    movsd   %xmm0, L_S1(%rsp)
    movsd   0(%r11,%r9,8), %xmm0
    movsd   %xmm0, L_S2(%rsp)
    movsd   56(%r11,%r9,8), %xmm0
    movsd   %xmm0, L_S3(%rsp)
    movsd   112(%r11,%r9,8), %xmm0
    movsd   %xmm0, L_S4(%rsp)

    # cp1 = (2*s0 - 7*s1 + 11*s2)/6
    movsd   L_S0(%rsp), %xmm0
    mulsd   .Lc_two(%rip), %xmm0
    movsd   L_S1(%rsp), %xmm1
    mulsd   .Lc_seven(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   L_S2(%rsp), %xmm1
    mulsd   .Lc_eleven(%rip), %xmm1
    addsd   %xmm1, %xmm0
    divsd   .Lc_six(%rip), %xmm0
    movsd   %xmm0, L_CP1(%rsp)

    # cp2 = (-s1 + 5*s2 + 2*s3)/6
    xorpd   %xmm0, %xmm0
    subsd   L_S1(%rsp), %xmm0
    movsd   L_S2(%rsp), %xmm1
    mulsd   .Lc_five(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   L_S3(%rsp), %xmm1
    mulsd   .Lc_two(%rip), %xmm1
    addsd   %xmm1, %xmm0
    divsd   .Lc_six(%rip), %xmm0
    movsd   %xmm0, L_CP2(%rsp)

    # cp3 = (2*s2 + 5*s3 - s4)/6
    movsd   L_S2(%rsp), %xmm0
    mulsd   .Lc_two(%rip), %xmm0
    movsd   L_S3(%rsp), %xmm1
    mulsd   .Lc_five(%rip), %xmm1
    addsd   %xmm1, %xmm0
    subsd   L_S4(%rsp), %xmm0
    divsd   .Lc_six(%rip), %xmm0
    movsd   %xmm0, L_CP3(%rsp)

    # cm1 = (-s0 + 5*s1 + 2*s2)/6
    xorpd   %xmm0, %xmm0
    subsd   L_S0(%rsp), %xmm0
    movsd   L_S1(%rsp), %xmm1
    mulsd   .Lc_five(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   L_S2(%rsp), %xmm1
    mulsd   .Lc_two(%rip), %xmm1
    addsd   %xmm1, %xmm0
    divsd   .Lc_six(%rip), %xmm0
    movsd   %xmm0, L_CM1(%rsp)

    # cm2 = (2*s1 + 5*s2 - s3)/6
    movsd   L_S1(%rsp), %xmm0
    mulsd   .Lc_two(%rip), %xmm0
    movsd   L_S2(%rsp), %xmm1
    mulsd   .Lc_five(%rip), %xmm1
    addsd   %xmm1, %xmm0
    subsd   L_S3(%rsp), %xmm0
    divsd   .Lc_six(%rip), %xmm0
    movsd   %xmm0, L_CM2(%rsp)

    # cm3 = (11*s2 - 7*s3 + 2*s4)/6
    movsd   L_S2(%rsp), %xmm0
    mulsd   .Lc_eleven(%rip), %xmm0
    movsd   L_S3(%rsp), %xmm1
    mulsd   .Lc_seven(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   L_S4(%rsp), %xmm1
    mulsd   .Lc_two(%rip), %xmm1
    addsd   %xmm1, %xmm0
    divsd   .Lc_six(%rip), %xmm0
    movsd   %xmm0, L_CM3(%rsp)

    # b1: t=s0-2*s1+s2, u=s0-4*s1+3*s2
    movsd   L_S0(%rsp), %xmm0
    movsd   L_S1(%rsp), %xmm1
    mulsd   .Lc_two(%rip), %xmm1
    subsd   %xmm1, %xmm0
    addsd   L_S2(%rsp), %xmm0

    movsd   L_S0(%rsp), %xmm1
    movsd   L_S1(%rsp), %xmm2
    mulsd   .Lc_four(%rip), %xmm2
    subsd   %xmm2, %xmm1
    movsd   L_S2(%rsp), %xmm2
    mulsd   .Lc_three(%rip), %xmm2
    addsd   %xmm2, %xmm1

    mulsd   %xmm0, %xmm0
    mulsd   .Lc_13_12(%rip), %xmm0
    mulsd   %xmm1, %xmm1
    mulsd   .Lc_quarter(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, L_B1(%rsp)

    # b2: t=s1-2*s2+s3, u=s1-s3
    movsd   L_S1(%rsp), %xmm0
    movsd   L_S2(%rsp), %xmm1
    mulsd   .Lc_two(%rip), %xmm1
    subsd   %xmm1, %xmm0
    addsd   L_S3(%rsp), %xmm0

    movsd   L_S1(%rsp), %xmm1
    subsd   L_S3(%rsp), %xmm1

    mulsd   %xmm0, %xmm0
    mulsd   .Lc_13_12(%rip), %xmm0
    mulsd   %xmm1, %xmm1
    mulsd   .Lc_quarter(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, L_B2(%rsp)

    # b3: t=s2-2*s3+s4, u=3*s2-4*s3+s4
    movsd   L_S2(%rsp), %xmm0
    movsd   L_S3(%rsp), %xmm1
    mulsd   .Lc_two(%rip), %xmm1
    subsd   %xmm1, %xmm0
    addsd   L_S4(%rsp), %xmm0

    movsd   L_S2(%rsp), %xmm1
    mulsd   .Lc_three(%rip), %xmm1
    movsd   L_S3(%rsp), %xmm2
    mulsd   .Lc_four(%rip), %xmm2
    subsd   %xmm2, %xmm1
    addsd   L_S4(%rsp), %xmm1

    mulsd   %xmm0, %xmm0
    mulsd   .Lc_13_12(%rip), %xmm0
    mulsd   %xmm1, %xmm1
    mulsd   .Lc_quarter(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, L_B3(%rsp)

    # tau = abs(b1-b3), then rescale all three smoothness measures
    movsd   L_B1(%rsp), %xmm0
    subsd   L_B3(%rsp), %xmm0
    andpd   .Labs_mask(%rip), %xmm0
    movsd   %xmm0, L_TAU(%rsp)

    movsd   L_B1(%rsp), %xmm1
    addsd   .Lc_eps_beta(%rip), %xmm1
    divsd   %xmm1, %xmm0
    addsd   .Lc_one(%rip), %xmm0
    movsd   %xmm0, L_B1(%rsp)

    movsd   L_TAU(%rsp), %xmm0
    movsd   L_B2(%rsp), %xmm1
    addsd   .Lc_eps_beta(%rip), %xmm1
    divsd   %xmm1, %xmm0
    addsd   .Lc_one(%rip), %xmm0
    movsd   %xmm0, L_B2(%rsp)

    movsd   L_TAU(%rsp), %xmm0
    movsd   L_B3(%rsp), %xmm1
    addsd   .Lc_eps_beta(%rip), %xmm1
    divsd   %xmm1, %xmm0
    addsd   .Lc_one(%rip), %xmm0
    movsd   %xmm0, L_B3(%rsp)

    # up weights: 0.1, 0.6, 0.3
    movsd   L_B1(%rsp), %xmm0
    mulsd   .Lc_01(%rip), %xmm0
    movsd   %xmm0, L_W1(%rsp)
    movsd   L_B2(%rsp), %xmm1
    mulsd   .Lc_06(%rip), %xmm1
    movsd   %xmm1, L_W2(%rsp)
    movsd   L_B3(%rsp), %xmm2
    mulsd   .Lc_03(%rip), %xmm2
    movsd   %xmm2, L_W3(%rsp)

    movsd   %xmm0, %xmm3
    addsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, L_SUM(%rsp)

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

    # um weights: 0.3, 0.6, 0.1
    movsd   L_B1(%rsp), %xmm0
    mulsd   .Lc_03(%rip), %xmm0
    movsd   %xmm0, L_W1(%rsp)
    movsd   L_B2(%rsp), %xmm1
    mulsd   .Lc_06(%rip), %xmm1
    movsd   %xmm1, L_W2(%rsp)
    movsd   L_B3(%rsp), %xmm2
    mulsd   .Lc_01(%rip), %xmm2
    movsd   %xmm2, L_W3(%rsp)

    movsd   %xmm0, %xmm3
    addsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, L_SUM(%rsp)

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

    # Apply flattening to both states.
    movsd   L_FLAT(%rsp), %xmm0
    movsd   .Lc_one(%rip), %xmm1
    subsd   %xmm0, %xmm1
    movsd   %xmm1, L_OMF(%rsp)

    movsd   L_UM(%rsp), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   L_S2(%rsp), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, L_UM(%rsp)

    movsd   L_UP(%rsp), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   L_S2(%rsp), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, L_UP(%rsp)

    # Monotonicity test.
    movsd   L_UP(%rsp), %xmm0
    subsd   L_S2(%rsp), %xmm0
    movsd   L_S2(%rsp), %xmm1
    subsd   L_UM(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jp      .Lreconstruct_store
    jbe     .Lreconstruct_collapse

.Lreconstruct_store:
    movsd   L_UM(%rsp), %xmm0
    movsd   %xmm0, L_QM(%rsp,%r9,8)
    movsd   L_UP(%rsp), %xmm0
    movsd   %xmm0, L_QP(%rsp,%r9,8)
    jmp     .Lreconstruct_next

.Lreconstruct_collapse:
    movsd   L_S2(%rsp), %xmm0
    movsd   %xmm0, L_QM(%rsp,%r9,8)
    movsd   %xmm0, L_QP(%rsp,%r9,8)

.Lreconstruct_next:
    incq    %r9
    cmpq    $7, %r9
    jb      .Lreconstruct_loop

    # Density and pressure floors.
    movsd   L_QM(%rsp), %xmm0
    maxsd   L_SMALLDENS(%rsp), %xmm0
    movsd   %xmm0, L_QM(%rsp)

    movsd   L_QM+32(%rsp), %xmm0
    maxsd   L_SMALLPRES(%rsp), %xmm0
    movsd   %xmm0, L_QM+32(%rsp)

    movsd   L_QP(%rsp), %xmm0
    maxsd   L_SMALLDENS(%rsp), %xmm0
    movsd   %xmm0, L_QP(%rsp)

    movsd   L_QP+32(%rsp), %xmm0
    maxsd   L_SMALLPRES(%rsp), %xmm0
    movsd   %xmm0, L_QP+32(%rsp)

    testq   %rbx, %rbx
    js      .Lcopy_prev

    # F = flux + 5*c
    movq    %rbx, %rax
    imulq   $40, %rax, %rax
    leaq    (%r13,%rax), %r10

    # m = min(L density,R density,L pressure,R pressure)
    movsd   L_PREVP(%rsp), %xmm0
    minsd   L_QM(%rsp), %xmm0
    minsd   L_PREVP+32(%rsp), %xmm0
    minsd   L_QM+32(%rsp), %xmm0
    ucomisd L_TINY(%rsp), %xmm0
    jb      .Lzero_flux

    # Sound speeds.
    movsd   L_PREVP+40(%rsp), %xmm0
    mulsd   L_PREVP+32(%rsp), %xmm0
    divsd   L_PREVP(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, L_AL(%rsp)

    movsd   L_QM+40(%rsp), %xmm0
    mulsd   L_QM+32(%rsp), %xmm0
    divsd   L_QM(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, L_AR(%rsp)

    # sl = min(L VELX-al, R VELX-ar)
    movsd   L_PREVP+8(%rsp), %xmm0
    subsd   L_AL(%rsp), %xmm0
    movsd   L_QM+8(%rsp), %xmm1
    subsd   L_AR(%rsp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, L_SL(%rsp)

    # sr = max(L VELX+al, R VELX+ar)
    movsd   L_PREVP+8(%rsp), %xmm0
    addsd   L_AL(%rsp), %xmm0
    movsd   L_QM+8(%rsp), %xmm1
    addsd   L_AR(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, L_SR(%rsp)

    # Conserved states and physical fluxes.
    leaq    L_PREVP(%rsp), %rdi
    leaq    L_UL(%rsp), %rsi
    CONS    %rdi, %rsi

    leaq    L_QM(%rsp), %rdi
    leaq    L_UR(%rsp), %rsi
    CONS    %rdi, %rsi

    leaq    L_PREVP(%rsp), %rdi
    leaq    L_UL(%rsp), %rsi
    leaq    L_FL(%rsp), %rdx
    PHYS    %rdi, %rsi, %rdx

    leaq    L_QM(%rsp), %rdi
    leaq    L_UR(%rsp), %rsi
    leaq    L_FR(%rsp), %rdx
    PHYS    %rdi, %rsi, %rdx

    # Select HLL only when requested by hybrid and either adjacent shock flag.
    testq   %rbp, %rbp
    je      .Lhllc_select
    movq    (%r15,%rbx,8), %rax
    orq     8(%r15,%rbx,8), %rax
    jne     .Lhll_select
    jmp     .Lhllc_select

.Lhll_select:
    movsd   L_SL(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja      .Luse_fl

    movsd   L_SR(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jb      .Luse_fr

    xorl    %eax, %eax
.Lhll_flux_loop:
    movsd   L_SR(%rsp), %xmm0
    mulsd   L_FL(%rsp,%rax,8), %xmm0

    movsd   L_SL(%rsp), %xmm1
    mulsd   L_FR(%rsp,%rax,8), %xmm1
    subsd   %xmm1, %xmm0

    movsd   L_SR(%rsp), %xmm1
    mulsd   L_SL(%rsp), %xmm1
    movsd   L_UR(%rsp,%rax,8), %xmm2
    subsd   L_UL(%rsp,%rax,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    movsd   L_SR(%rsp), %xmm1
    subsd   L_SL(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, (%r10,%rax,8)

    incq    %rax
    cmpq    $5, %rax
    jb      .Lhll_flux_loop
    jmp     .Lafter_riemann

.Lhllc_select:
    movsd   L_SL(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae     .Luse_fl

    movsd   L_SR(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jb      .Luse_fr

    # HLLC contact speed and star pressure.
    movsd   L_SL(%rsp), %xmm0
    subsd   L_PREVP+8(%rsp), %xmm0
    mulsd   L_PREVP(%rsp), %xmm0
    movsd   %xmm0, L_LM(%rsp)

    movsd   L_SR(%rsp), %xmm0
    subsd   L_QM+8(%rsp), %xmm0
    mulsd   L_QM(%rsp), %xmm0
    movsd   %xmm0, L_RM(%rsp)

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

    subsd   L_PREVP+8(%rsp), %xmm0
    mulsd   L_LM(%rsp), %xmm0
    addsd   L_PREVP+32(%rsp), %xmm0
    movsd   %xmm0, L_PSTAR(%rsp)

    movsd   L_CONTACT(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae     .Lstar_left
    jmp     .Lstar_right

.Lstar_left:
    movsd   L_SL(%rsp), %xmm0
    movsd   %xmm0, L_BOUND(%rsp)
    leaq    L_PREVP(%rsp), %rdi
    leaq    L_UL(%rsp), %rsi
    leaq    L_FL(%rsp), %r8
    jmp     .Lstar_common

.Lstar_right:
    movsd   L_SR(%rsp), %xmm0
    movsd   %xmm0, L_BOUND(%rsp)
    leaq    L_QM(%rsp), %rdi
    leaq    L_UR(%rsp), %rsi
    leaq    L_FR(%rsp), %r8

.Lstar_common:
    movsd   L_BOUND(%rsp), %xmm0
    subsd   8(%rdi), %xmm0
    movsd   %xmm0, L_NUMER(%rsp)

    movsd   L_BOUND(%rsp), %xmm0
    subsd   L_CONTACT(%rsp), %xmm0
    movsd   %xmm0, L_DENOM(%rsp)

    # us[0]
    movsd   0(%rdi), %xmm0
    mulsd   L_NUMER(%rsp), %xmm0
    divsd   L_DENOM(%rsp), %xmm0
    movsd   %xmm0, L_US(%rsp)

    # us[2]
    movsd   16(%rsi), %xmm0
    mulsd   L_NUMER(%rsp), %xmm0
    divsd   L_DENOM(%rsp), %xmm0
    movsd   %xmm0, L_US+16(%rsp)

    # us[3]
    movsd   24(%rsi), %xmm0
    mulsd   L_NUMER(%rsp), %xmm0
    divsd   L_DENOM(%rsp), %xmm0
    movsd   %xmm0, L_US+24(%rsp)

    # us[1]
    movsd   L_US(%rsp), %xmm0
    mulsd   L_CONTACT(%rsp), %xmm0
    movsd   %xmm0, L_US+8(%rsp)

    # us[4]
    movsd   32(%rsi), %xmm0
    mulsd   L_NUMER(%rsp), %xmm0
    movsd   L_PSTAR(%rsp), %xmm1
    mulsd   L_CONTACT(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   32(%rdi), %xmm1
    mulsd   8(%rdi), %xmm1
    subsd   %xmm1, %xmm0
    divsd   L_DENOM(%rsp), %xmm0
    movsd   %xmm0, L_US+32(%rsp)

    xorl    %eax, %eax
.Lstar_flux_loop:
    movsd   L_US(%rsp,%rax,8), %xmm0
    subsd   (%rsi,%rax,8), %xmm0
    mulsd   L_BOUND(%rsp), %xmm0
    addsd   (%r8,%rax,8), %xmm0
    movsd   %xmm0, (%r10,%rax,8)
    incq    %rax
    cmpq    $5, %rax
    jb      .Lstar_flux_loop
    jmp     .Lafter_riemann

.Luse_fl:
    leaq    L_FL(%rsp), %rsi
    jmp     .Lcopy_five_flux

.Luse_fr:
    leaq    L_FR(%rsp), %rsi

.Lcopy_five_flux:
    xorl    %eax, %eax
.Lcopy_five_flux_loop:
    movsd   (%rsi,%rax,8), %xmm0
    movsd   %xmm0, (%r10,%rax,8)
    incq    %rax
    cmpq    $5, %rax
    jb      .Lcopy_five_flux_loop
    jmp     .Lafter_riemann

.Lzero_flux:
    xorpd   %xmm0, %xmm0
    xorl    %eax, %eax
.Lzero_flux_loop:
    movsd   %xmm0, (%r10,%rax,8)
    incq    %rax
    cmpq    $5, %rax
    jb      .Lzero_flux_loop

.Lafter_riemann:
    # Optional artificial viscosity.
    movsd   L_CVISC(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je      .Lcopy_prev

    # r11 = &Q(c,0)
    movq    %rbx, %rax
    imulq   $56, %rax, %rax
    leaq    168(%r12,%rax), %r11

    # d = Q(c-1,VELX)-Q(c,VELX), with negative d replaced by zero
    movsd   -48(%r11), %xmm0
    subsd   8(%r11), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja      .Lviscosity_positive_d
    xorpd   %xmm0, %xmm0
.Lviscosity_positive_d:
    mulsd   L_CVISC(%rsp), %xmm0
    movsd   %xmm0, L_NU(%rsp)

    leaq    -56(%r11), %rdi
    leaq    L_UL(%rsp), %rsi
    CONS    %rdi, %rsi

    movq    %r11, %rdi
    leaq    L_UR(%rsp), %rsi
    CONS    %rdi, %rsi

    xorl    %eax, %eax
.Lviscosity_flux_loop:
    movsd   L_UL(%rsp,%rax,8), %xmm0
    subsd   L_UR(%rsp,%rax,8), %xmm0
    mulsd   L_NU(%rsp), %xmm0
    addsd   (%r10,%rax,8), %xmm0
    movsd   %xmm0, (%r10,%rax,8)
    incq    %rax
    cmpq    $5, %rax
    jb      .Lviscosity_flux_loop

.Lcopy_prev:
    xorl    %eax, %eax
.Lcopy_prev_loop:
    movsd   L_QP(%rsp,%rax,8), %xmm0
    movsd   %xmm0, L_PREVP(%rsp,%rax,8)
    incq    %rax
    cmpq    $7, %rax
    jb      .Lcopy_prev_loop

    incq    %rbx
    cmpq    %r14, %rbx
    jle     .Louter_loop

    addq    $768, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size ni_faceflux, .-ni_faceflux
    .section .note.GNU-stack,"",@progbits
