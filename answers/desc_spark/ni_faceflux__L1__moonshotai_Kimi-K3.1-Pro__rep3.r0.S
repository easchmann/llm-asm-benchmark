    .section .rodata
    .p2align 4
C_ABS:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
C_ZERO_DEN:
    .double 1.0e-99
C_EPS36:
    .double 1.0e-36
C_ONE:
    .double 1.0
C_HALF:
    .double 0.5
C_QUARTER:
    .double 0.25
C_085:
    .double 0.85
C_075:
    .double 0.75
C_010:
    .double 0.10
C_050:
    .double 0.50
C_TWO:
    .double 2.0
C_THREE:
    .double 3.0
C_FOUR:
    .double 4.0
C_FIVE:
    .double 5.0
C_SIX:
    .double 6.0
C_SEVEN:
    .double 7.0
C_ELEVEN:
    .double 11.0
C_13_12:
    .double 1.0833333333333333333333333333333333
C_W01:
    .double 0.1
C_W03:
    .double 0.3
C_W06:
    .double 0.6

    .equ L_TINY,    -48
    .equ L_SMALLD,  -56
    .equ L_SMALLP,  -64
    .equ L_CVISC,   -72
    .equ L_HYBRID,  -80
    .equ L_LEFT,    -88
    .equ L_RIGHT,   -96
    .equ L_N,       -104

    .equ L_R1,      -112
    .equ L_R2,      -120
    .equ L_R3,      -128
    .equ L_L1,      -136
    .equ L_L2,      -144
    .equ L_L3,      -152
    .equ L_B1,      -160
    .equ L_B2,      -168
    .equ L_B3,      -176
    .equ L_C1,      -184
    .equ L_C2,      -192
    .equ L_C3,      -200
    .equ L_RR,      -208
    .equ L_LR,      -216

    .equ L_UL,      -224
    .equ L_UR,      -264
    .equ L_FL,      -304
    .equ L_FR,      -344
    .equ L_SL,      -384
    .equ L_SR,      -392
    .equ L_QS,      -400
    .equ L_PS,      -408
    .equ L_S,       -416
    .equ L_NK,      -424
    .equ L_DK,      -432
    .equ L_US,      -472
    .equ L_OUT,     -512

    .macro MAKE_UF st, up, fp
    movsd   0(\st), %xmm0
    movsd   %xmm0, 0(\up)
    movsd   8(\st), %xmm1

    movapd  %xmm0, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, 8(\up)

    movsd   16(\st), %xmm3
    movapd  %xmm0, %xmm4
    mulsd   %xmm3, %xmm4
    movsd   %xmm4, 16(\up)

    movsd   24(\st), %xmm5
    movapd  %xmm0, %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, 24(\up)

    movapd  %xmm1, %xmm7
    mulsd   %xmm1, %xmm7
    movapd  %xmm3, %xmm8
    mulsd   %xmm3, %xmm8
    addsd   %xmm8, %xmm7
    movapd  %xmm5, %xmm8
    mulsd   %xmm5, %xmm8
    addsd   %xmm8, %xmm7
    mulsd   %xmm0, %xmm7
    mulsd   C_HALF(%rip), %xmm7
    addsd   48(\st), %xmm7
    movsd   %xmm7, 32(\up)

    movsd   0(\up), %xmm8
    mulsd   %xmm1, %xmm8
    movsd   %xmm8, 0(\fp)

    movsd   8(\up), %xmm8
    mulsd   %xmm1, %xmm8
    addsd   32(\st), %xmm8
    movsd   %xmm8, 8(\fp)

    movsd   16(\up), %xmm8
    mulsd   %xmm1, %xmm8
    movsd   %xmm8, 16(\fp)

    movsd   24(\up), %xmm8
    mulsd   %xmm1, %xmm8
    movsd   %xmm8, 24(\fp)

    movsd   32(\up), %xmm8
    addsd   32(\st), %xmm8
    mulsd   %xmm1, %xmm8
    movsd   %xmm8, 32(\fp)
    .endm

    .macro HLL_ONE off
    movsd   %xmm8, %xmm0
    mulsd   L_FL+\off(%rbp), %xmm0
    movsd   %xmm9, %xmm1
    mulsd   L_FR+\off(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   L_UR+\off(%rbp), %xmm1
    subsd   L_UL+\off(%rbp), %xmm1
    mulsd   %xmm11, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm10, %xmm0
    movsd   %xmm0, L_OUT+\off(%rbp)
    .endm

    .macro STAR_ONE off
    movsd   L_US+\off(%rbp), %xmm0
    subsd   \off(%rsi), %xmm0
    mulsd   L_S(%rbp), %xmm0
    addsd   \off(%rdx), %xmm0
    movsd   %xmm0, L_OUT+\off(%rbp)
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
    subq    $512, %rsp

    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %r8, %r15
    movq    %rcx, L_HYBRID(%rbp)
    movsd   %xmm0, L_TINY(%rbp)
    movsd   %xmm1, L_SMALLD(%rbp)
    movsd   %xmm2, L_SMALLP(%rbp)
    movsd   %xmm3, L_CVISC(%rbp)

    /* Allocate flat[N], left[N][7], right[N][7], where N=n+2. */
    movq    %r12, %rax
    addq    $2, %rax
    movq    %rax, L_N(%rbp)
    imulq   $120, %rax, %rcx
    subq    %rcx, %rsp
    movq    %rsp, %rbx
    leaq    (%rbx,%rax,8), %rcx
    movq    %rcx, L_LEFT(%rbp)
    imulq   $56, %rax, %rdx
    leaq    (%rcx,%rdx), %rdx
    movq    %rdx, L_RIGHT(%rbp)

    /* Flattening coefficients, cells -1 through n. */
    leaq    112(%r13), %r9
    xorl    %r10d, %r10d
.Lflat_loop:
    movsd   88(%r9), %xmm0
    subsd   -24(%r9), %xmm0
    andpd   C_ABS(%rip), %xmm0

    movsd   144(%r9), %xmm1
    subsd   -80(%r9), %xmm1
    andpd   C_ABS(%rip), %xmm1

    movsd   C_ZERO_DEN(%rip), %xmm2
    maxsd   %xmm1, %xmm2
    movapd  %xmm0, %xmm3
    divsd   %xmm2, %xmm3

    movsd   40(%r9), %xmm6
    mulsd   32(%r9), %xmm6
    movapd  %xmm0, %xmm7
    divsd   %xmm6, %xmm7

    movsd   C_085(%rip), %xmm4
    subsd   %xmm3, %xmm4
    divsd   C_010(%rip), %xmm4
    minsd   C_ONE(%rip), %xmm4
    xorpd   %xmm5, %xmm5
    maxsd   %xmm5, %xmm4

    movsd   64(%r9), %xmm5
    comisd  8(%r9), %xmm5
    jnb     .Lflat_one

    movsd   C_075(%rip), %xmm5
    subsd   %xmm7, %xmm5
    divsd   C_050(%rip), %xmm5
    minsd   C_ONE(%rip), %xmm5
    maxsd   %xmm4, %xmm5
    minsd   C_ONE(%rip), %xmm5
    jmp     .Lflat_store

.Lflat_one:
    movsd   C_ONE(%rip), %xmm5

.Lflat_store:
    movsd   %xmm5, (%rbx,%r10,8)
    addq    $56, %r9
    incq    %r10
    cmpq    L_N(%rbp), %r10
    jl      .Lflat_loop

    /* Seventh-order candidates with nonlinear WENO weights. */
    leaq    112(%r13), %r9
    movq    L_LEFT(%rbp), %r8
    movq    L_RIGHT(%rbp), %r11
    xorl    %r10d, %r10d

.Lrecon_cell:
    xorl    %ecx, %ecx

.Lrecon_variable:
    movsd   -112(%r9,%rcx,8), %xmm0
    movsd   -56(%r9,%rcx,8), %xmm1
    movsd   0(%r9,%rcx,8), %xmm2
    movsd   56(%r9,%rcx,8), %xmm3
    movsd   112(%r9,%rcx,8), %xmm4

    /* R1 = (2*s0 - 7*s1 + 11*s2)/6. */
    movapd  %xmm0, %xmm5
    addsd   %xmm5, %xmm5
    movapd  %xmm1, %xmm6
    mulsd   C_SEVEN(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movapd  %xmm2, %xmm6
    mulsd   C_ELEVEN(%rip), %xmm6
    addsd   %xmm6, %xmm5
    divsd   C_SIX(%rip), %xmm5
    movsd   %xmm5, L_R1(%rbp)

    /* R2 = (-s1 + 5*s2 + 2*s3)/6. */
    movapd  %xmm2, %xmm5
    mulsd   C_FIVE(%rip), %xmm5
    movapd  %xmm3, %xmm6
    addsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    subsd   %xmm1, %xmm5
    divsd   C_SIX(%rip), %xmm5
    movsd   %xmm5, L_R2(%rbp)

    /* R3 = (2*s2 + 5*s3 - s4)/6. */
    movapd  %xmm2, %xmm5
    addsd   %xmm5, %xmm5
    movapd  %xmm3, %xmm6
    mulsd   C_FIVE(%rip), %xmm6
    addsd   %xmm6, %xmm5
    subsd   %xmm4, %xmm5
    divsd   C_SIX(%rip), %xmm5
    movsd   %xmm5, L_R3(%rbp)

    /* L1 = (-s0 + 5*s1 + 2*s2)/6. */
    movapd  %xmm1, %xmm5
    mulsd   C_FIVE(%rip), %xmm5
    movapd  %xmm2, %xmm6
    addsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    subsd   %xmm0, %xmm5
    divsd   C_SIX(%rip), %xmm5
    movsd   %xmm5, L_L1(%rbp)

    /* L2 = (2*s1 + 5*s2 - s3)/6. */
    movapd  %xmm1, %xmm5
    addsd   %xmm5, %xmm5
    movapd  %xmm2, %xmm6
    mulsd   C_FIVE(%rip), %xmm6
    addsd   %xmm6, %xmm5
    subsd   %xmm3, %xmm5
    divsd   C_SIX(%rip), %xmm5
    movsd   %xmm5, L_L2(%rbp)

    /* L3 = (11*s2 - 7*s3 + 2*s4)/6. */
    movapd  %xmm2, %xmm5
    mulsd   C_ELEVEN(%rip), %xmm5
    movapd  %xmm3, %xmm6
    mulsd   C_SEVEN(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movapd  %xmm4, %xmm6
    addsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    divsd   C_SIX(%rip), %xmm5
    movsd   %xmm5, L_L3(%rbp)

    /* b1. */
    movapd  %xmm1, %xmm5
    addsd   %xmm5, %xmm5
    movapd  %xmm0, %xmm7
    subsd   %xmm5, %xmm7
    addsd   %xmm2, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   C_13_12(%rip), %xmm7

    movapd  %xmm1, %xmm5
    mulsd   C_FOUR(%rip), %xmm5
    movapd  %xmm0, %xmm8
    subsd   %xmm5, %xmm8
    movapd  %xmm2, %xmm5
    mulsd   C_THREE(%rip), %xmm5
    addsd   %xmm5, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   C_QUARTER(%rip), %xmm8
    addsd   %xmm8, %xmm7
    movsd   %xmm7, L_B1(%rbp)

    /* b2. */
    movapd  %xmm2, %xmm5
    addsd   %xmm5, %xmm5
    movapd  %xmm1, %xmm7
    subsd   %xmm5, %xmm7
    addsd   %xmm3, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   C_13_12(%rip), %xmm7

    movapd  %xmm1, %xmm8
    subsd   %xmm3, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   C_QUARTER(%rip), %xmm8
    addsd   %xmm8, %xmm7
    movsd   %xmm7, L_B2(%rbp)

    /* b3. */
    movapd  %xmm3, %xmm5
    addsd   %xmm5, %xmm5
    movapd  %xmm2, %xmm7
    subsd   %xmm5, %xmm7
    addsd   %xmm4, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   C_13_12(%rip), %xmm7

    movapd  %xmm2, %xmm5
    mulsd   C_THREE(%rip), %xmm5
    movapd  %xmm3, %xmm6
    mulsd   C_FOUR(%rip), %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm4, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   C_QUARTER(%rip), %xmm5
    addsd   %xmm5, %xmm7
    movsd   %xmm7, L_B3(%rbp)

    /* tau and c1,c2,c3. */
    movsd   L_B1(%rbp), %xmm5
    subsd   L_B3(%rbp), %xmm5
    andpd   C_ABS(%rip), %xmm5

    movsd   L_B1(%rbp), %xmm6
    addsd   C_EPS36(%rip), %xmm6
    movapd  %xmm5, %xmm7
    divsd   %xmm6, %xmm7
    addsd   C_ONE(%rip), %xmm7
    movsd   %xmm7, L_C1(%rbp)

    movsd   L_B2(%rbp), %xmm6
    addsd   C_EPS36(%rip), %xmm6
    movapd  %xmm5, %xmm7
    divsd   %xmm6, %xmm7
    addsd   C_ONE(%rip), %xmm7
    movsd   %xmm7, L_C2(%rbp)

    movsd   L_B3(%rbp), %xmm6
    addsd   C_EPS36(%rip), %xmm6
    movapd  %xmm5, %xmm7
    divsd   %xmm6, %xmm7
    addsd   C_ONE(%rip), %xmm7
    movsd   %xmm7, L_C3(%rbp)

    /* Right weights and reconstructed value. */
    movsd   L_C1(%rbp), %xmm8
    mulsd   C_W01(%rip), %xmm8
    movsd   L_C2(%rbp), %xmm9
    mulsd   C_W06(%rip), %xmm9
    movsd   L_C3(%rbp), %xmm10
    mulsd   C_W03(%rip), %xmm10

    movapd  %xmm8, %xmm11
    addsd   %xmm9, %xmm11
    addsd   %xmm10, %xmm11

    movsd   L_R1(%rbp), %xmm12
    mulsd   %xmm8, %xmm12
    movsd   L_R2(%rbp), %xmm13
    mulsd   %xmm9, %xmm13
    addsd   %xmm13, %xmm12
    movsd   L_R3(%rbp), %xmm13
    mulsd   %xmm10, %xmm13
    addsd   %xmm13, %xmm12
    divsd   %xmm11, %xmm12
    movsd   %xmm12, L_RR(%rbp)

    /* Left weights and reconstructed value. */
    movsd   L_C1(%rbp), %xmm8
    mulsd   C_W03(%rip), %xmm8
    movsd   L_C2(%rbp), %xmm9
    mulsd   C_W06(%rip), %xmm9
    movsd   L_C3(%rbp), %xmm10
    mulsd   C_W01(%rip), %xmm10

    movapd  %xmm8, %xmm11
    addsd   %xmm9, %xmm11
    addsd   %xmm10, %xmm11

    movsd   L_L1(%rbp), %xmm12
    mulsd   %xmm8, %xmm12
    movsd   L_L2(%rbp), %xmm13
    mulsd   %xmm9, %xmm13
    addsd   %xmm13, %xmm12
    movsd   L_L3(%rbp), %xmm13
    mulsd   %xmm10, %xmm13
    addsd   %xmm13, %xmm12
    divsd   %xmm11, %xmm12
    movsd   %xmm12, L_LR(%rbp)

    /* Flatten and apply the monotonicity constraint. */
    movsd   (%rbx,%r10,8), %xmm13
    movapd  %xmm13, %xmm5
    mulsd   L_RR(%rbp), %xmm5
    movsd   C_ONE(%rip), %xmm6
    subsd   %xmm13, %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5

    movapd  %xmm13, %xmm7
    mulsd   L_LR(%rbp), %xmm7
    addsd   %xmm6, %xmm7

    movapd  %xmm5, %xmm8
    subsd   %xmm2, %xmm8
    movapd  %xmm2, %xmm9
    subsd   %xmm7, %xmm9
    mulsd   %xmm9, %xmm8
    xorpd   %xmm10, %xmm10
    comisd  %xmm10, %xmm8
    jbe     .Lmono_center
    jmp     .Lmono_store

.Lmono_center:
    movapd  %xmm2, %xmm5
    movapd  %xmm2, %xmm7

.Lmono_store:
    movsd   %xmm7, (%r8,%rcx,8)
    movsd   %xmm5, (%r11,%rcx,8)

    incq    %rcx
    cmpq    $7, %rcx
    jl      .Lrecon_variable

    /* Density and pressure floors. */
    movsd   0(%r8), %xmm0
    maxsd   L_SMALLD(%rbp), %xmm0
    movsd   %xmm0, 0(%r8)
    movsd   0(%r11), %xmm0
    maxsd   L_SMALLD(%rbp), %xmm0
    movsd   %xmm0, 0(%r11)

    movsd   32(%r8), %xmm0
    maxsd   L_SMALLP(%rbp), %xmm0
    movsd   %xmm0, 32(%r8)
    movsd   32(%r11), %xmm0
    maxsd   L_SMALLP(%rbp), %xmm0
    movsd   %xmm0, 32(%r11)

    addq    $56, %r9
    addq    $56, %r8
    addq    $56, %r11
    incq    %r10
    cmpq    L_N(%rbp), %r10
    jl      .Lrecon_cell

    /* Face loop. */
    movq    L_RIGHT(%rbp), %r8
    movq    L_LEFT(%rbp), %r9
    addq    $56, %r9
    leaq    112(%r13), %r10
    movq    %r15, %r11
    xorl    %ebx, %ebx

.Lface_loop:
    movsd   0(%r8), %xmm0
    minsd   0(%r9), %xmm0
    minsd   32(%r8), %xmm0
    minsd   32(%r9), %xmm0
    comisd  L_TINY(%rbp), %xmm0
    jb      .Lzero_flux

    /* Sound speeds and signal velocities. */
    movsd   40(%r8), %xmm0
    mulsd   32(%r8), %xmm0
    divsd   0(%r8), %xmm0
    sqrtsd  %xmm0, %xmm0

    movsd   8(%r8), %xmm1
    movapd  %xmm1, %xmm2
    subsd   %xmm0, %xmm2

    movsd   40(%r9), %xmm3
    mulsd   32(%r9), %xmm3
    divsd   0(%r9), %xmm3
    sqrtsd  %xmm3, %xmm3

    movsd   8(%r9), %xmm4
    movapd  %xmm4, %xmm5
    subsd   %xmm3, %xmm5
    minsd   %xmm5, %xmm2

    addsd   %xmm1, %xmm0
    addsd   %xmm4, %xmm3
    maxsd   %xmm3, %xmm0

    movsd   %xmm2, L_SL(%rbp)
    movsd   %xmm0, L_SR(%rbp)

    /* Conserved variables and physical fluxes on both sides. */
    leaq    L_UL(%rbp), %rdi
    leaq    L_FL(%rbp), %rsi
    MAKE_UF %r8, %rdi, %rsi

    leaq    L_UR(%rbp), %rdi
    leaq    L_FR(%rbp), %rsi
    MAKE_UF %r9, %rdi, %rsi

    movq    L_HYBRID(%rbp), %rax
    testq   %rax, %rax
    jz      .Lnonhybrid
    movq    (%r14,%rbx,8), %rax
    orq     8(%r14,%rbx,8), %rax
    testq   %rax, %rax
    jz      .Lnonhybrid

    xorpd   %xmm0, %xmm0
    movsd   L_SL(%rbp), %xmm1
    comisd  %xmm0, %xmm1
    ja      .Lcopy_fl
    movsd   L_SR(%rbp), %xmm1
    comisd  %xmm0, %xmm1
    jb      .Lcopy_fr
    jmp     .Ldo_hll

.Lnonhybrid:
    xorpd   %xmm0, %xmm0
    movsd   L_SL(%rbp), %xmm1
    comisd  %xmm0, %xmm1
    jae     .Lcopy_fl
    movsd   L_SR(%rbp), %xmm1
    comisd  %xmm0, %xmm1
    jb      .Lcopy_fr
    jmp     .Lhllc

    /* HLL flux for hybrid shocked faces. */
.Ldo_hll:
    movsd   L_SR(%rbp), %xmm8
    movsd   L_SL(%rbp), %xmm9
    movapd  %xmm8, %xmm10
    subsd   %xmm9, %xmm10
    movapd  %xmm8, %xmm11
    mulsd   %xmm9, %xmm11

    HLL_ONE 0
    HLL_ONE 8
    HLL_ONE 16
    HLL_ONE 24
    HLL_ONE 32
    jmp     .Lviscosity

    /* HLLC flux. */
.Lhllc:
    movsd   0(%r8), %xmm0
    movsd   L_SL(%rbp), %xmm1
    subsd   8(%r8), %xmm1
    mulsd   %xmm1, %xmm0

    movsd   0(%r9), %xmm2
    movsd   L_SR(%rbp), %xmm3
    subsd   8(%r9), %xmm3
    mulsd   %xmm3, %xmm2

    movapd  %xmm2, %xmm4
    mulsd   8(%r9), %xmm4
    movapd  %xmm0, %xmm5
    mulsd   8(%r8), %xmm5
    subsd   %xmm5, %xmm4
    addsd   32(%r8), %xmm4
    subsd   32(%r9), %xmm4
    movapd  %xmm2, %xmm6
    subsd   %xmm0, %xmm6
    divsd   %xmm6, %xmm4
    movsd   %xmm4, L_QS(%rbp)

    movapd  %xmm4, %xmm1
    subsd   8(%r8), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   32(%r8), %xmm1
    movsd   %xmm1, L_PS(%rbp)

    xorpd   %xmm0, %xmm0
    movsd   L_QS(%rbp), %xmm1
    comisd  %xmm0, %xmm1
    jae     .Lhllc_use_left
    jmp     .Lhllc_use_right

.Lhllc_use_left:
    movq    %r8, %rdi
    leaq    L_UL(%rbp), %rsi
    leaq    L_FL(%rbp), %rdx
    movsd   L_SL(%rbp), %xmm0
    movsd   %xmm0, L_S(%rbp)
    jmp     .Lhllc_selected

.Lhllc_use_right:
    movq    %r9, %rdi
    leaq    L_UR(%rbp), %rsi
    leaq    L_FR(%rbp), %rdx
    movsd   L_SR(%rbp), %xmm0
    movsd   %xmm0, L_S(%rbp)

.Lhllc_selected:
    movsd   L_S(%rbp), %xmm0
    subsd   8(%rdi), %xmm0
    movsd   %xmm0, L_NK(%rbp)
    movsd   L_S(%rbp), %xmm1
    subsd   L_QS(%rbp), %xmm1
    movsd   %xmm1, L_DK(%rbp)

    movsd   0(%rdi), %xmm2
    mulsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    movsd   %xmm2, L_US(%rbp)
    movapd  %xmm2, %xmm3
    mulsd   L_QS(%rbp), %xmm3
    movsd   %xmm3, L_US+8(%rbp)

    movsd   16(%rsi), %xmm4
    mulsd   L_NK(%rbp), %xmm4
    divsd   L_DK(%rbp), %xmm4
    movsd   %xmm4, L_US+16(%rbp)

    movsd   24(%rsi), %xmm4
    mulsd   L_NK(%rbp), %xmm4
    divsd   L_DK(%rbp), %xmm4
    movsd   %xmm4, L_US+24(%rbp)

    movsd   32(%rsi), %xmm4
    mulsd   L_NK(%rbp), %xmm4
    movsd   L_PS(%rbp), %xmm5
    mulsd   L_QS(%rbp), %xmm5
    addsd   %xmm5, %xmm4
    movsd   32(%rdi), %xmm5
    mulsd   8(%rdi), %xmm5
    subsd   %xmm5, %xmm4
    divsd   L_DK(%rbp), %xmm4
    movsd   %xmm4, L_US+32(%rbp)

    STAR_ONE 0
    STAR_ONE 8
    STAR_ONE 16
    STAR_ONE 24
    STAR_ONE 32
    jmp     .Lviscosity

.Lcopy_fl:
    leaq    L_FL(%rbp), %rdi
    jmp     .Lcopy_selected

.Lcopy_fr:
    leaq    L_FR(%rbp), %rdi

.Lcopy_selected:
    leaq    L_OUT(%rbp), %rsi
    movl    $5, %ecx
.Lcopy_selected_loop:
    movsd   (%rdi), %xmm0
    movsd   %xmm0, (%rsi)
    addq    $8, %rdi
    addq    $8, %rsi
    decl    %ecx
    jnz     .Lcopy_selected_loop
    jmp     .Lviscosity

.Lzero_flux:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, L_OUT(%rbp)
    movsd   %xmm0, L_OUT+8(%rbp)
    movsd   %xmm0, L_OUT+16(%rbp)
    movsd   %xmm0, L_OUT+24(%rbp)
    movsd   %xmm0, L_OUT+32(%rbp)

    /* Artificial viscosity, also applied to tiny-state zero fluxes. */
.Lviscosity:
    movsd   L_CVISC(%rbp), %xmm15
    xorpd   %xmm14, %xmm14
    ucomisd %xmm14, %xmm15
    je      .Lno_viscosity

    movsd   8(%r10), %xmm0
    subsd   64(%r10), %xmm0
    maxsd   %xmm14, %xmm0
    mulsd   %xmm15, %xmm0
    movapd  %xmm0, %xmm15

    /* Mass component. */
    movsd   0(%r10), %xmm0
    subsd   56(%r10), %xmm0
    mulsd   %xmm15, %xmm0
    movsd   L_OUT(%rbp), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, L_OUT(%rbp)

    /* X-momentum component. */
    movsd   0(%r10), %xmm0
    mulsd   8(%r10), %xmm0
    movsd   56(%r10), %xmm1
    mulsd   64(%r10), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   %xmm15, %xmm0
    movsd   L_OUT+8(%rbp), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, L_OUT+8(%rbp)

    /* Y-momentum component. */
    movsd   0(%r10), %xmm0
    mulsd   16(%r10), %xmm0
    movsd   56(%r10), %xmm1
    mulsd   72(%r10), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   %xmm15, %xmm0
    movsd   L_OUT+16(%rbp), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, L_OUT+16(%rbp)

    /* Z-momentum component. */
    movsd   0(%r10), %xmm0
    mulsd   24(%r10), %xmm0
    movsd   56(%r10), %xmm1
    mulsd   80(%r10), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   %xmm15, %xmm0
    movsd   L_OUT+24(%rbp), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, L_OUT+24(%rbp)

    /* Energy component. */
    movsd   8(%r10), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   16(%r10), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%r10), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   0(%r10), %xmm0
    mulsd   C_HALF(%rip), %xmm0
    addsd   48(%r10), %xmm0

    movsd   64(%r10), %xmm2
    mulsd   %xmm2, %xmm2
    movsd   72(%r10), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm2
    movsd   80(%r10), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm2
    mulsd   56(%r10), %xmm2
    mulsd   C_HALF(%rip), %xmm2
    addsd   104(%r10), %xmm2

    subsd   %xmm2, %xmm0
    mulsd   %xmm15, %xmm0
    movsd   L_OUT+32(%rbp), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, L_OUT+32(%rbp)

.Lno_viscosity:
    movsd   L_OUT(%rbp), %xmm0
    movsd   %xmm0, 0(%r11)
    movsd   L_OUT+8(%rbp), %xmm0
    movsd   %xmm0, 8(%r11)
    movsd   L_OUT+16(%rbp), %xmm0
    movsd   %xmm0, 16(%r11)
    movsd   L_OUT+24(%rbp), %xmm0
    movsd   %xmm0, 24(%r11)
    movsd   L_OUT+32(%rbp), %xmm0
    movsd   %xmm0, 32(%r11)

    addq    $56, %r8
    addq    $56, %r9
    addq    $56, %r10
    addq    $40, %r11
    incq    %rbx
    cmpq    %r12, %rbx
    jle     .Lface_loop

    leaq    -40(%rbp), %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size ni_faceflux, .-ni_faceflux
    .section .note.GNU-stack,"",@progbits
