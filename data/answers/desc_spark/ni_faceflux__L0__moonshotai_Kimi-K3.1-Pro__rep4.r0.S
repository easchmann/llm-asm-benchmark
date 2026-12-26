.section .rodata
.p2align 4
.LC_ABS_MASK:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.LC_SIGN_MASK:
    .quad 0x8000000000000000, 0x8000000000000000

.p2align 3
.LC_ZERO:       .double 0.0
.LC_ONE:        .double 1.0
.LC_TWO:        .double 2.0
.LC_THREE:      .double 3.0
.LC_FOUR:       .double 4.0
.LC_FIVE:       .double 5.0
.LC_SIX:        .double 6.0
.LC_SEVEN:      .double 7.0
.LC_ELEVEN:     .double 11.0
.LC_HALF:       .double 0.5
.LC_QUARTER:    .double 0.25
.LC_P01:        .double 0.1
.LC_P03:        .double 0.3
.LC_P06:        .double 0.6
.LC_P085:       .double 0.85
.LC_P075:       .double 0.75
.LC_P050:       .double 0.50
.LC_13_OVER_12: .double 1.083333333333333333333333333333
.LC_1EM99:      .double 1e-99
.LC_1EM36:      .double 1e-36

.set QM,        0
.set QP,        56
.set PREVP,     112
.set UL,        168
.set UR,        208
.set FL,        248
.set FR,        288
.set US,        328
.set C1,        368
.set C2,        376
.set C3,        384
.set M1,        392
.set M2,        400
.set M3,        408
.set B1,        416
.set B2,        424
.set B3,        432
.set TAU,       440
.set W1,        448
.set W2,        456
.set W3,        464
.set SUM,       472
.set UP,        480
.set UM,        488
.set FVAL,      496
.set QPTR,      504
.set TINY,      512
.set SMALLD,    520
.set SMALLP,    528
.set CVISC,     536
.set HYBRID,    544
.set HLL,       552
.set FPTR,      560
.set SL,        568
.set SR,        576
.set LM,        584
.set RM,        592
.set CONTACT,   600
.set PSTAR,     608
.set BOUND,     616
.set NUMER,     624
.set DENOM,     632
.set UN,        640
.set NU,        648
.set FRAME_SIZE, 672

# Convert a primitive state to conservative variables.
# Arguments are registers containing the state and output addresses.
# Clobbers xmm0-xmm2.
.macro CONS state, out
    movsd   0(\state), %xmm0
    movsd   %xmm0, 0(\out)

    movsd   8(\state), %xmm1
    movapd  %xmm0, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, 8(\out)

    movsd   16(\state), %xmm1
    movapd  %xmm0, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, 16(\out)

    movsd   24(\state), %xmm1
    movapd  %xmm0, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, 24(\out)

    movsd   8(\state), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   16(\state), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   24(\state), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1

    movsd   .LC_HALF(%rip), %xmm2
    mulsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm2
    addsd   48(\state), %xmm2
    movsd   %xmm2, 32(\out)
.endm

# Physical flux from a primitive state and its conservative variables.
# Clobbers rax and xmm0-xmm1.
.macro PHYS state, consv, out
    movsd   8(\state), %xmm0
    xorl    %eax, %eax
.Lphys_loop\@:
    movsd   (\consv,%rax,1), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (\out,%rax,1)
    addq    $8, %rax
    cmpq    $40, %rax
    jne     .Lphys_loop\@

    movsd   8(\out), %xmm1
    addsd   32(\state), %xmm1
    movsd   %xmm1, 8(\out)

    movsd   32(\consv), %xmm1
    addsd   32(\state), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 32(\out)
.endm

.text
.globl ni_faceflux
.type ni_faceflux, @function
ni_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $FRAME_SIZE, %rsp

    movq    %rdi, %r12             # n
    movq    %rsi, %r13             # q
    movq    %rdx, %r14             # shock
    movq    %r8,  %r15             # flux
    movq    %rcx, HYBRID(%rsp)
    movsd   %xmm0, TINY(%rsp)
    movsd   %xmm1, SMALLD(%rsp)
    movsd   %xmm2, SMALLP(%rsp)
    movsd   %xmm3, CVISC(%rsp)

    movq    $-1, %rbx              # c = -1

.Lcell_loop:
    # r10 = &Q(c,0)
    leaq    3(%rbx), %rax
    imulq   $56, %rax, %rax
    leaq    (%r13,%rax), %r10
    movq    %r10, QPTR(%rsp)

    # ------------------------- flattening -------------------------
    # dp = abs(Q(c+1,PRES) - Q(c-1,PRES))
    movsd   88(%r10), %xmm0
    subsd   -24(%r10), %xmm0
    andpd   .LC_ABS_MASK(%rip), %xmm0

    # dp2 = abs(Q(c+2,PRES) - Q(c-2,PRES))
    movsd   144(%r10), %xmm1
    subsd   -80(%r10), %xmm1
    andpd   .LC_ABS_MASK(%rip), %xmm1

    movsd   .LC_1EM99(%rip), %xmm2
    comisd  %xmm2, %xmm1
    ja      .Lflat_den_ready
    movapd  %xmm2, %xmm1
.Lflat_den_ready:
    # xmm3 = b
    movapd  %xmm0, %xmm3
    divsd   %xmm1, %xmm3

    # xmm0 = z = dp / (gamma * pressure)
    movsd   40(%r10), %xmm4
    mulsd   32(%r10), %xmm4
    divsd   %xmm4, %xmm0

    # xmm5 = clamp((0.85-b)/0.10, 0, 1)
    movsd   .LC_P085(%rip), %xmm5
    subsd   %xmm3, %xmm5
    divsd   .LC_P01(%rip), %xmm5
    minsd   .LC_ONE(%rip), %xmm5
    maxsd   .LC_ZERO(%rip), %xmm5

    # Default f is one.
    movsd   .LC_ONE(%rip), %xmm6

    # Test Q(c+1,VELX) < Q(c,VELX).
    movsd   64(%r10), %xmm7
    comisd  8(%r10), %xmm7
    jae     .Lflat_f_done

    # fz = min((0.75-z)/0.50, 1)
    movsd   .LC_P075(%rip), %xmm7
    subsd   %xmm0, %xmm7
    divsd   .LC_P050(%rip), %xmm7
    minsd   .LC_ONE(%rip), %xmm7

    # f = max(a,fz)
    maxsd   %xmm7, %xmm5
    movapd  %xmm5, %xmm6

.Lflat_f_done:
    minsd   .LC_ONE(%rip), %xmm6
    movsd   %xmm6, FVAL(%rsp)

    # ------------------------- reconstruct ------------------------
    xorl    %r11d, %r11d            # byte offset of variable v

.Lreconstruct_v:
    movq    QPTR(%rsp), %r10

    # s0,...,s4
    movsd   -112(%r10,%r11,1), %xmm0
    movsd   -56(%r10,%r11,1),  %xmm1
    movsd   0(%r10,%r11,1),    %xmm2
    movsd   56(%r10,%r11,1),   %xmm3
    movsd   112(%r10,%r11,1),  %xmm4

    # cp1 = (2*s0 - 7*s1 + 11*s2)/6
    movsd   .LC_TWO(%rip), %xmm5
    mulsd   %xmm0, %xmm5
    movsd   .LC_SEVEN(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    subsd   %xmm6, %xmm5
    movsd   .LC_ELEVEN(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    divsd   .LC_SIX(%rip), %xmm5
    movsd   %xmm5, C1(%rsp)

    # cp2 = (-s1 + 5*s2 + 2*s3)/6
    movapd  %xmm1, %xmm5
    xorpd   .LC_SIGN_MASK(%rip), %xmm5
    movsd   .LC_FIVE(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   .LC_TWO(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    divsd   .LC_SIX(%rip), %xmm5
    movsd   %xmm5, C2(%rsp)

    # cp3 = (2*s2 + 5*s3 - s4)/6
    movsd   .LC_TWO(%rip), %xmm5
    mulsd   %xmm2, %xmm5
    movsd   .LC_FIVE(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    subsd   %xmm4, %xmm5
    divsd   .LC_SIX(%rip), %xmm5
    movsd   %xmm5, C3(%rsp)

    # cm1 = (-s0 + 5*s1 + 2*s2)/6
    movapd  %xmm0, %xmm5
    xorpd   .LC_SIGN_MASK(%rip), %xmm5
    movsd   .LC_FIVE(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm5
    movsd   .LC_TWO(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    divsd   .LC_SIX(%rip), %xmm5
    movsd   %xmm5, M1(%rsp)

    # cm2 = (2*s1 + 5*s2 - s3)/6
    movsd   .LC_TWO(%rip), %xmm5
    mulsd   %xmm1, %xmm5
    movsd   .LC_FIVE(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    subsd   %xmm3, %xmm5
    divsd   .LC_SIX(%rip), %xmm5
    movsd   %xmm5, M2(%rsp)

    # cm3 = (11*s2 - 7*s3 + 2*s4)/6
    movsd   .LC_ELEVEN(%rip), %xmm5
    mulsd   %xmm2, %xmm5
    movsd   .LC_SEVEN(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    subsd   %xmm6, %xmm5
    movsd   .LC_TWO(%rip), %xmm6
    mulsd   %xmm4, %xmm6
    addsd   %xmm6, %xmm5
    divsd   .LC_SIX(%rip), %xmm5
    movsd   %xmm5, M3(%rsp)

    # b1: t=s0-2*s1+s2, u=s0-4*s1+3*s2
    movapd  %xmm0, %xmm5
    movsd   .LC_TWO(%rip), %xmm7
    mulsd   %xmm1, %xmm7
    subsd   %xmm7, %xmm5
    addsd   %xmm2, %xmm5

    movapd  %xmm0, %xmm6
    movsd   .LC_FOUR(%rip), %xmm7
    mulsd   %xmm1, %xmm7
    subsd   %xmm7, %xmm6
    movsd   .LC_THREE(%rip), %xmm7
    mulsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm6

    movapd  %xmm5, %xmm7
    mulsd   %xmm5, %xmm7
    mulsd   .LC_13_OVER_12(%rip), %xmm7
    movapd  %xmm6, %xmm8
    mulsd   %xmm6, %xmm8
    mulsd   .LC_QUARTER(%rip), %xmm8
    addsd   %xmm8, %xmm7
    movsd   %xmm7, B1(%rsp)

    # b2: t=s1-2*s2+s3, u=s1-s3
    movapd  %xmm1, %xmm5
    movsd   .LC_TWO(%rip), %xmm7
    mulsd   %xmm2, %xmm7
    subsd   %xmm7, %xmm5
    addsd   %xmm3, %xmm5

    movapd  %xmm1, %xmm6
    subsd   %xmm3, %xmm6

    movapd  %xmm5, %xmm7
    mulsd   %xmm5, %xmm7
    mulsd   .LC_13_OVER_12(%rip), %xmm7
    movapd  %xmm6, %xmm8
    mulsd   %xmm6, %xmm8
    mulsd   .LC_QUARTER(%rip), %xmm8
    addsd   %xmm8, %xmm7
    movsd   %xmm7, B2(%rsp)

    # b3: t=s2-2*s3+s4, u=3*s2-4*s3+s4
    movapd  %xmm2, %xmm5
    movsd   .LC_TWO(%rip), %xmm7
    mulsd   %xmm3, %xmm7
    subsd   %xmm7, %xmm5
    addsd   %xmm4, %xmm5

    movsd   .LC_THREE(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    movsd   .LC_FOUR(%rip), %xmm7
    mulsd   %xmm3, %xmm7
    subsd   %xmm7, %xmm6
    addsd   %xmm4, %xmm6

    movapd  %xmm5, %xmm7
    mulsd   %xmm5, %xmm7
    mulsd   .LC_13_OVER_12(%rip), %xmm7
    movapd  %xmm6, %xmm8
    mulsd   %xmm6, %xmm8
    mulsd   .LC_QUARTER(%rip), %xmm8
    addsd   %xmm8, %xmm7
    movsd   %xmm7, B3(%rsp)

    # tau = abs(b1-b3)
    movsd   B1(%rsp), %xmm5
    subsd   B3(%rsp), %xmm5
    andpd   .LC_ABS_MASK(%rip), %xmm5
    movsd   %xmm5, TAU(%rsp)

    # b1,b2,b3 = 1 + tau/(b+1e-36)
    movsd   TAU(%rsp), %xmm7
    movsd   B1(%rsp), %xmm6
    addsd   .LC_1EM36(%rip), %xmm6
    divsd   %xmm6, %xmm7
    addsd   .LC_ONE(%rip), %xmm7
    movsd   %xmm7, B1(%rsp)

    movsd   TAU(%rsp), %xmm7
    movsd   B2(%rsp), %xmm6
    addsd   .LC_1EM36(%rip), %xmm6
    divsd   %xmm6, %xmm7
    addsd   .LC_ONE(%rip), %xmm7
    movsd   %xmm7, B2(%rsp)

    movsd   TAU(%rsp), %xmm7
    movsd   B3(%rsp), %xmm6
    addsd   .LC_1EM36(%rip), %xmm6
    divsd   %xmm6, %xmm7
    addsd   .LC_ONE(%rip), %xmm7
    movsd   %xmm7, B3(%rsp)

    # Weights for up: 0.1, 0.6, 0.3
    movsd   .LC_P01(%rip), %xmm5
    mulsd   B1(%rsp), %xmm5
    movsd   %xmm5, W1(%rsp)
    movsd   .LC_P06(%rip), %xmm5
    mulsd   B2(%rsp), %xmm5
    movsd   %xmm5, W2(%rsp)
    movsd   .LC_P03(%rip), %xmm5
    mulsd   B3(%rsp), %xmm5
    movsd   %xmm5, W3(%rsp)

    movsd   W1(%rsp), %xmm8
    addsd   W2(%rsp), %xmm8
    addsd   W3(%rsp), %xmm8
    movsd   %xmm8, SUM(%rsp)

    movsd   W1(%rsp), %xmm5
    divsd   SUM(%rsp), %xmm5
    mulsd   C1(%rsp), %xmm5
    movsd   W2(%rsp), %xmm6
    divsd   SUM(%rsp), %xmm6
    mulsd   C2(%rsp), %xmm6
    addsd   %xmm6, %xmm5
    movsd   W3(%rsp), %xmm6
    divsd   SUM(%rsp), %xmm6
    mulsd   C3(%rsp), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, UP(%rsp)

    # Weights for um: 0.3, 0.6, 0.1
    movsd   .LC_P03(%rip), %xmm5
    mulsd   B1(%rsp), %xmm5
    movsd   %xmm5, W1(%rsp)
    movsd   .LC_P06(%rip), %xmm5
    mulsd   B2(%rsp), %xmm5
    movsd   %xmm5, W2(%rsp)
    movsd   .LC_P01(%rip), %xmm5
    mulsd   B3(%rsp), %xmm5
    movsd   %xmm5, W3(%rsp)

    movsd   W1(%rsp), %xmm8
    addsd   W2(%rsp), %xmm8
    addsd   W3(%rsp), %xmm8
    movsd   %xmm8, SUM(%rsp)

    movsd   W1(%rsp), %xmm5
    divsd   SUM(%rsp), %xmm5
    mulsd   M1(%rsp), %xmm5
    movsd   W2(%rsp), %xmm6
    divsd   SUM(%rsp), %xmm6
    mulsd   M2(%rsp), %xmm6
    addsd   %xmm6, %xmm5
    movsd   W3(%rsp), %xmm6
    divsd   SUM(%rsp), %xmm6
    mulsd   M3(%rsp), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, UM(%rsp)

    # Flatten both states toward s2.
    movsd   FVAL(%rsp), %xmm7
    movsd   .LC_ONE(%rip), %xmm8
    subsd   %xmm7, %xmm8          # 1-f

    movapd  %xmm7, %xmm5
    mulsd   UM(%rsp), %xmm5
    movapd  %xmm8, %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, UM(%rsp)

    movapd  %xmm7, %xmm5
    mulsd   UP(%rsp), %xmm5
    movapd  %xmm8, %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, UP(%rsp)

    # Monotonicity test: (up-s2)*(s2-um) <= 0
    movsd   UP(%rsp), %xmm7
    subsd   %xmm2, %xmm7
    movapd  %xmm2, %xmm8
    subsd   UM(%rsp), %xmm8
    mulsd   %xmm8, %xmm7
    xorpd   %xmm8, %xmm8
    comisd  %xmm7, %xmm8
    jae     .Lrecon_center

    movsd   UM(%rsp), %xmm0
    movsd   UP(%rsp), %xmm1
    jmp     .Lrecon_store

.Lrecon_center:
    movapd  %xmm2, %xmm0
    movapd  %xmm2, %xmm1

.Lrecon_store:
    movsd   %xmm0, QM(%rsp,%r11,1)
    movsd   %xmm1, QP(%rsp,%r11,1)
    addq    $8, %r11
    cmpq    $56, %r11
    jne     .Lreconstruct_v

    # Density and pressure floors.
    movsd   QM(%rsp), %xmm0
    comisd  SMALLD(%rsp), %xmm0
    jae     .Lqm_d_ok
    movsd   SMALLD(%rsp), %xmm0
    movsd   %xmm0, QM(%rsp)
.Lqm_d_ok:
    movsd   QM+32(%rsp), %xmm0
    comisd  SMALLP(%rsp), %xmm0
    jae     .Lqm_p_ok
    movsd   SMALLP(%rsp), %xmm0
    movsd   %xmm0, QM+32(%rsp)
.Lqm_p_ok:
    movsd   QP(%rsp), %xmm0
    comisd  SMALLD(%rsp), %xmm0
    jae     .Lqp_d_ok
    movsd   SMALLD(%rsp), %xmm0
    movsd   %xmm0, QP(%rsp)
.Lqp_d_ok:
    movsd   QP+32(%rsp), %xmm0
    comisd  SMALLP(%rsp), %xmm0
    jae     .Lqp_p_ok
    movsd   SMALLP(%rsp), %xmm0
    movsd   %xmm0, QP+32(%rsp)
.Lqp_p_ok:

    testq   %rbx, %rbx
    js      .Lsave_prev

    # F = flux + 5*c
    leaq    (%rbx,%rbx,4), %rax
    leaq    (%r15,%rax,8), %r8
    movq    %r8, FPTR(%rsp)

    # hll = hybrid && (shock[c] || shock[c+1])
    movq    $0, HLL(%rsp)
    cmpq    $0, HYBRID(%rsp)
    je      .Lhll_ready
    movq    (%r14,%rbx,8), %rax
    testq   %rax, %rax
    jne     .Lhll_set
    movq    8(%r14,%rbx,8), %rax
    testq   %rax, %rax
    je      .Lhll_ready
.Lhll_set:
    movq    $1, HLL(%rsp)
.Lhll_ready:

    # m = min(left density, right density, left pressure, right pressure)
    movsd   PREVP(%rsp), %xmm0
    minsd   QM(%rsp), %xmm0
    minsd   PREVP+32(%rsp), %xmm0
    minsd   QM+32(%rsp), %xmm0

    comisd  TINY(%rsp), %xmm0
    jae     .Lriemann_nonzero

    movq    FPTR(%rsp), %r8
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%r8)
    movsd   %xmm0, 8(%r8)
    movsd   %xmm0, 16(%r8)
    movsd   %xmm0, 24(%r8)
    movsd   %xmm0, 32(%r8)
    jmp     .Lafter_riemann

.Lriemann_nonzero:
    # Sound speeds.
    movsd   PREVP+40(%rsp), %xmm1
    mulsd   PREVP+32(%rsp), %xmm1
    divsd   PREVP(%rsp), %xmm1
    sqrtsd  %xmm1, %xmm1           # al

    movsd   QM+40(%rsp), %xmm2
    mulsd   QM+32(%rsp), %xmm2
    divsd   QM(%rsp), %xmm2
    sqrtsd  %xmm2, %xmm2           # ar

    # sl = min(Lvx-al, Rvx-ar)
    movsd   PREVP+8(%rsp), %xmm3
    subsd   %xmm1, %xmm3
    movsd   QM+8(%rsp), %xmm4
    subsd   %xmm2, %xmm4
    minsd   %xmm4, %xmm3
    movsd   %xmm3, SL(%rsp)

    # sr = max(Lvx+al, Rvx+ar)
    movsd   PREVP+8(%rsp), %xmm5
    addsd   %xmm1, %xmm5
    movsd   QM+8(%rsp), %xmm6
    addsd   %xmm2, %xmm6
    maxsd   %xmm6, %xmm5
    movsd   %xmm5, SR(%rsp)

    # Conservative states and physical fluxes.
    leaq    PREVP(%rsp), %r10
    leaq    UL(%rsp), %r11
    CONS    %r10, %r11

    leaq    QM(%rsp), %r10
    leaq    UR(%rsp), %r11
    CONS    %r10, %r11

    leaq    PREVP(%rsp), %r10
    leaq    UL(%rsp), %r11
    leaq    FL(%rsp), %r9
    PHYS    %r10, %r11, %r9

    leaq    QM(%rsp), %r10
    leaq    UR(%rsp), %r11
    leaq    FR(%rsp), %r9
    PHYS    %r10, %r11, %r9

    cmpq    $0, HLL(%rsp)
    jne     .Lhll_tests

    # HLLC wave selection.
    movsd   SL(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jae     .Lcopy_fl              # sl >= 0

    movsd   SR(%rsp), %xmm0
    comisd  %xmm1, %xmm0
    jb      .Lcopy_fr              # sr < 0
    jmp     .Lhllc

.Lhll_tests:
    movsd   SL(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      .Lcopy_fl              # sl > 0

    movsd   SR(%rsp), %xmm0
    comisd  %xmm1, %xmm0
    jb      .Lcopy_fr              # sr < 0
    jmp     .Lhll_general

.Lcopy_fl:
    leaq    FL(%rsp), %r9
    jmp     .Lcopy_flux
.Lcopy_fr:
    leaq    FR(%rsp), %r9
.Lcopy_flux:
    movq    FPTR(%rsp), %r8
    xorl    %eax, %eax
.Lcopy_flux_loop:
    movsd   (%r9,%rax,1), %xmm0
    movsd   %xmm0, (%r8,%rax,1)
    addq    $8, %rax
    cmpq    $40, %rax
    jne     .Lcopy_flux_loop
    jmp     .Lafter_riemann

    # Central HLL flux.
.Lhll_general:
    movsd   SR(%rsp), %xmm7
    mulsd   SL(%rsp), %xmm7        # sr*sl
    movsd   SR(%rsp), %xmm8
    subsd   SL(%rsp), %xmm8        # sr-sl

    movq    FPTR(%rsp), %r8
    xorl    %r9d, %r9d
.Lhll_general_loop:
    movsd   SR(%rsp), %xmm0
    mulsd   FL(%rsp,%r9,1), %xmm0
    movsd   SL(%rsp), %xmm1
    mulsd   FR(%rsp,%r9,1), %xmm1
    subsd   %xmm1, %xmm0

    movsd   UR(%rsp,%r9,1), %xmm2
    subsd   UL(%rsp,%r9,1), %xmm2
    mulsd   %xmm7, %xmm2
    addsd   %xmm2, %xmm0
    divsd   %xmm8, %xmm0
    movsd   %xmm0, (%r8,%r9,1)

    addq    $8, %r9
    cmpq    $40, %r9
    jne     .Lhll_general_loop
    jmp     .Lafter_riemann

    # HLLC contact and star states.
.Lhllc:
    movsd   SL(%rsp), %xmm0
    subsd   PREVP+8(%rsp), %xmm0
    mulsd   PREVP(%rsp), %xmm0
    movsd   %xmm0, LM(%rsp)

    movsd   SR(%rsp), %xmm0
    subsd   QM+8(%rsp), %xmm0
    mulsd   QM(%rsp), %xmm0
    movsd   %xmm0, RM(%rsp)

    movsd   RM(%rsp), %xmm0
    mulsd   QM+8(%rsp), %xmm0
    movsd   LM(%rsp), %xmm1
    mulsd   PREVP+8(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    addsd   PREVP+32(%rsp), %xmm0
    subsd   QM+32(%rsp), %xmm0

    movsd   RM(%rsp), %xmm1
    subsd   LM(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, CONTACT(%rsp)

    movsd   CONTACT(%rsp), %xmm0
    subsd   PREVP+8(%rsp), %xmm0
    mulsd   LM(%rsp), %xmm0
    addsd   PREVP+32(%rsp), %xmm0
    movsd   %xmm0, PSTAR(%rsp)

    movsd   CONTACT(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jae     .Lstar_left

    # Right star state.
    leaq    QM(%rsp), %r10         # primitive state
    leaq    UR(%rsp), %r11         # conservative state
    leaq    FR(%rsp), %r9          # physical flux
    movsd   SR(%rsp), %xmm0
    movsd   %xmm0, BOUND(%rsp)
    jmp     .Lstar_common

.Lstar_left:
    leaq    PREVP(%rsp), %r10
    leaq    UL(%rsp), %r11
    leaq    FL(%rsp), %r9
    movsd   SL(%rsp), %xmm0
    movsd   %xmm0, BOUND(%rsp)

.Lstar_common:
    movsd   8(%r10), %xmm0
    movsd   %xmm0, UN(%rsp)

    movsd   BOUND(%rsp), %xmm1
    subsd   %xmm0, %xmm1
    movsd   %xmm1, NUMER(%rsp)

    movsd   BOUND(%rsp), %xmm1
    subsd   CONTACT(%rsp), %xmm1
    movsd   %xmm1, DENOM(%rsp)

    # us[0]
    movsd   0(%r10), %xmm1
    mulsd   NUMER(%rsp), %xmm1
    divsd   DENOM(%rsp), %xmm1
    movsd   %xmm1, US(%rsp)

    # us[2], us[3]
    movsd   16(%r11), %xmm2
    mulsd   NUMER(%rsp), %xmm2
    divsd   DENOM(%rsp), %xmm2
    movsd   %xmm2, US+16(%rsp)

    movsd   24(%r11), %xmm2
    mulsd   NUMER(%rsp), %xmm2
    divsd   DENOM(%rsp), %xmm2
    movsd   %xmm2, US+24(%rsp)

    # us[1] = us[0]*contact
    movsd   US(%rsp), %xmm2
    mulsd   CONTACT(%rsp), %xmm2
    movsd   %xmm2, US+8(%rsp)

    # us[4]
    movsd   32(%r11), %xmm1
    mulsd   NUMER(%rsp), %xmm1
    movsd   PSTAR(%rsp), %xmm2
    mulsd   CONTACT(%rsp), %xmm2
    addsd   %xmm2, %xmm1
    movsd   32(%r10), %xmm2
    mulsd   UN(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    divsd   DENOM(%rsp), %xmm1
    movsd   %xmm1, US+32(%rsp)

    # F = physical flux + bound*(us-u)
    movq    FPTR(%rsp), %r8
    movsd   BOUND(%rsp), %xmm7
    xorl    %eax, %eax
.Lstar_flux_loop:
    movsd   (%r9,%rax,1), %xmm0
    movsd   US(%rsp,%rax,1), %xmm1
    subsd   (%r11,%rax,1), %xmm1
    mulsd   %xmm7, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r8,%rax,1)
    addq    $8, %rax
    cmpq    $40, %rax
    jne     .Lstar_flux_loop

.Lafter_riemann:
    # Artificial viscosity.
    movsd   CVISC(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    je      .Lsave_prev

    # a = &Q(c-1,0), b = &Q(c,0)
    leaq    2(%rbx), %rax
    imulq   $56, %rax, %rax
    leaq    (%r13,%rax), %r10
    leaq    56(%r10), %r9

    movsd   8(%r10), %xmm0
    subsd   8(%r9), %xmm0          # d
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      .Lvisc_d_positive
    movapd  %xmm1, %xmm0
.Lvisc_d_positive:
    mulsd   CVISC(%rsp), %xmm0
    movsd   %xmm0, NU(%rsp)

    leaq    UL(%rsp), %r11
    CONS    %r10, %r11

    movq    %r9, %r10
    leaq    UR(%rsp), %r11
    CONS    %r10, %r11

    movq    FPTR(%rsp), %r8
    movsd   NU(%rsp), %xmm7
    xorl    %eax, %eax
.Lvisc_flux_loop:
    movsd   UL(%rsp,%rax,1), %xmm1
    subsd   UR(%rsp,%rax,1), %xmm1
    mulsd   %xmm7, %xmm1
    movsd   (%r8,%rax,1), %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r8,%rax,1)
    addq    $8, %rax
    cmpq    $40, %rax
    jne     .Lvisc_flux_loop

.Lsave_prev:
    xorl    %eax, %eax
.Lsave_prev_loop:
    movsd   QP(%rsp,%rax,1), %xmm0
    movsd   %xmm0, PREVP(%rsp,%rax,1)
    addq    $8, %rax
    cmpq    $56, %rax
    jne     .Lsave_prev_loop

    incq    %rbx
    cmpq    %r12, %rbx
    jle     .Lcell_loop

    addq    $FRAME_SIZE, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size ni_faceflux, .-ni_faceflux
.section .note.GNU-stack,"",@progbits
