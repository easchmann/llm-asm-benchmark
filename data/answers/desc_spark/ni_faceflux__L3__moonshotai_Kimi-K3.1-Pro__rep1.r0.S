    .equ ARG_TINY,      -48
    .equ ARG_SD,        -56
    .equ ARG_SP,        -64
    .equ ARG_CVISC,     -72
    .equ ARG_HYBRID,    -80
    .equ LOC_COEFF,     -88
    .equ LOC_REC,       -96
    .equ LOC_NCELL,    -104
    .equ LOC_NU,       -112

    .equ L_RHO,        -120
    .equ L_U,          -128
    .equ L_P,          -136
    .equ L_A,          -144
    .equ R_RHO,        -152
    .equ R_U,          -160
    .equ R_P,          -168
    .equ R_A,          -176
    .equ V_SL,         -184
    .equ V_SR,         -192
    .equ V_ML,         -200
    .equ V_MR,         -208
    .equ V_QS,         -216
    .equ V_PS,         -224
    .equ V_S,          -232

    .equ UL,           -280
    .equ UR,           -328
    .equ FL,           -376
    .equ FR,           -424
    .equ ST,           -472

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

    movq    %rdi, %r12              # n
    movq    %rsi, %r13              # q
    movq    %rdx, %r14              # shock
    movq    %r8,  %r15              # flux
    movq    %rcx, ARG_HYBRID(%rbp)
    movsd   %xmm0, ARG_TINY(%rbp)
    movsd   %xmm1, ARG_SD(%rbp)
    movsd   %xmm2, ARG_SP(%rbp)
    movsd   %xmm3, ARG_CVISC(%rbp)

    # Allocate n+2 coefficients and n+2 records of fourteen doubles.
    # Each record is left[7], right[7].
    leaq    2(%r12), %rcx
    movq    %rcx, LOC_NCELL(%rbp)
    imulq   $120, %rcx, %rax
    addq    $15, %rax
    andq    $-16, %rax
    subq    %rax, %rsp
    movq    %rsp, LOC_COEFF(%rbp)
    movq    %rcx, %rdx
    shlq    $3, %rdx
    leaq    (%rsp,%rdx), %rax
    movq    %rax, LOC_REC(%rbp)

    # ------------------------------------------------------------------
    # 1. Pressure flattening coefficients, cells -1 through n.
    # ------------------------------------------------------------------
    xorl    %r8d, %r8d
.Lflat_loop:
    cmpq    LOC_NCELL(%rbp), %r8
    jge     .Lflat_done

    movq    %r8, %rax
    imulq   $56, %rax, %rax
    leaq    (%r13,%rax), %rdi       # q base for cell c-2

    movsd   200(%rdi), %xmm0        # p[c+1] - p[c-1]
    subsd   88(%rdi), %xmm0
    andpd   C_ABS(%rip), %xmm0      # d

    movsd   256(%rdi), %xmm1        # p[c+2] - p[c-2]
    subsd   32(%rdi), %xmm1
    andpd   C_ABS(%rip), %xmm1
    maxsd   C_EPS99(%rip), %xmm1

    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2            # b

    movsd   152(%rdi), %xmm3        # gamma[c] * p[c]
    mulsd   144(%rdi), %xmm3
    movapd  %xmm0, %xmm4
    divsd   %xmm3, %xmm4            # z

    movsd   C_085(%rip), %xmm5
    subsd   %xmm2, %xmm5
    divsd   C_010(%rip), %xmm5
    xorpd   %xmm6, %xmm6
    maxsd   %xmm6, %xmm5
    movsd   C_1(%rip), %xmm6
    minsd   %xmm6, %xmm5            # first candidate, clamped to 0..1

    movsd   C_075(%rip), %xmm7
    subsd   %xmm4, %xmm7
    divsd   C_HALF(%rip), %xmm7
    minsd   %xmm6, %xmm7            # second candidate, capped at one

    maxsd   %xmm7, %xmm5
    minsd   %xmm6, %xmm5

    movsd   176(%rdi), %xmm0        # u[c+1]
    comisd  120(%rdi), %xmm0        # compare against u[c]
    jb      .Lflat_store
    movsd   C_1(%rip), %xmm5

.Lflat_store:
    movq    LOC_COEFF(%rbp), %rax
    movsd   %xmm5, (%rax,%r8,8)
    incq    %r8
    jmp     .Lflat_loop

.Lflat_done:

    # ------------------------------------------------------------------
    # 2. WENO reconstruction of all seven variables.
    # ------------------------------------------------------------------
    xorl    %r8d, %r8d
.Lrec_cell_loop:
    cmpq    LOC_NCELL(%rbp), %r8
    jge     .Lrec_cells_done

    movq    %r8, %rax
    imulq   $56, %rax, %rax
    leaq    (%r13,%rax), %rdi       # s0 for variable zero

    movq    %r8, %rax
    imulq   $112, %rax, %rax
    addq    LOC_REC(%rbp), %rax
    movq    %rax, %rsi              # output record

    movl    $7, %r9d
.Lrec_var_loop:
    movsd   0(%rdi), %xmm8          # s0
    movsd   56(%rdi), %xmm9         # s1
    movsd   112(%rdi), %xmm10       # s2
    movsd   168(%rdi), %xmm11       # s3
    movsd   224(%rdi), %xmm12       # s4

    # b1
    movapd  %xmm8, %xmm0
    movapd  %xmm9, %xmm1
    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    addsd   %xmm10, %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   C_13_12(%rip), %xmm0

    movapd  %xmm8, %xmm1
    movapd  %xmm9, %xmm13
    mulsd   C_4(%rip), %xmm13
    subsd   %xmm13, %xmm1
    movapd  %xmm10, %xmm13
    mulsd   C_3(%rip), %xmm13
    addsd   %xmm13, %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   C_QUARTER(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm0, %xmm2            # b1

    # b2
    movapd  %xmm9, %xmm0
    movapd  %xmm10, %xmm1
    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    addsd   %xmm11, %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   C_13_12(%rip), %xmm0

    movapd  %xmm9, %xmm1
    subsd   %xmm11, %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   C_QUARTER(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm0, %xmm3            # b2

    # b3
    movapd  %xmm10, %xmm0
    movapd  %xmm11, %xmm1
    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    addsd   %xmm12, %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   C_13_12(%rip), %xmm0

    movapd  %xmm10, %xmm1
    mulsd   C_3(%rip), %xmm1
    movapd  %xmm11, %xmm13
    mulsd   C_4(%rip), %xmm13
    subsd   %xmm13, %xmm1
    addsd   %xmm12, %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   C_QUARTER(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm0, %xmm4            # b3

    # tau and c1,c2,c3
    movapd  %xmm2, %xmm0
    subsd   %xmm4, %xmm0
    andpd   C_ABS(%rip), %xmm0      # tau

    movapd  %xmm0, %xmm5
    movapd  %xmm2, %xmm1
    addsd   C_EPS36(%rip), %xmm1
    divsd   %xmm1, %xmm5
    addsd   C_1(%rip), %xmm5        # c1

    movapd  %xmm0, %xmm6
    movapd  %xmm3, %xmm1
    addsd   C_EPS36(%rip), %xmm1
    divsd   %xmm1, %xmm6
    addsd   C_1(%rip), %xmm6        # c2

    movapd  %xmm0, %xmm7
    movapd  %xmm4, %xmm1
    addsd   C_EPS36(%rip), %xmm1
    divsd   %xmm1, %xmm7
    addsd   C_1(%rip), %xmm7        # c3

    # Right-face weights: 0.1*c1, 0.6*c2, 0.3*c3.
    movapd  %xmm5, %xmm0
    mulsd   C_01(%rip), %xmm0
    movapd  %xmm6, %xmm1
    mulsd   C_06(%rip), %xmm1
    movapd  %xmm7, %xmm2
    mulsd   C_03(%rip), %xmm2
    movapd  %xmm0, %xmm3
    addsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3            # right weight sum

    # 2*s0 - 7*s1 + 11*s2
    movapd  %xmm8, %xmm14
    addsd   %xmm14, %xmm14
    movapd  %xmm9, %xmm15
    mulsd   C_7(%rip), %xmm15
    subsd   %xmm15, %xmm14
    movapd  %xmm10, %xmm15
    mulsd   C_11(%rip), %xmm15
    addsd   %xmm15, %xmm14
    mulsd   %xmm14, %xmm0
    movapd  %xmm0, %xmm13           # right accumulator

    # -s1 + 5*s2 + 2*s3
    movapd  %xmm10, %xmm14
    mulsd   C_5(%rip), %xmm14
    subsd   %xmm9, %xmm14
    movapd  %xmm11, %xmm15
    addsd   %xmm15, %xmm15
    addsd   %xmm15, %xmm14
    mulsd   %xmm14, %xmm1
    addsd   %xmm1, %xmm13

    # 2*s2 + 5*s3 - s4
    movapd  %xmm10, %xmm14
    addsd   %xmm14, %xmm14
    movapd  %xmm11, %xmm15
    mulsd   C_5(%rip), %xmm15
    addsd   %xmm15, %xmm14
    subsd   %xmm12, %xmm14
    mulsd   %xmm14, %xmm2
    addsd   %xmm2, %xmm13

    mulsd   C_6(%rip), %xmm3
    divsd   %xmm3, %xmm13           # unmixed right value

    # Left-face weights: 0.3*c1, 0.6*c2, 0.1*c3.
    movapd  %xmm5, %xmm0
    mulsd   C_03(%rip), %xmm0
    movapd  %xmm6, %xmm1
    mulsd   C_06(%rip), %xmm1
    movapd  %xmm7, %xmm2
    mulsd   C_01(%rip), %xmm2
    movapd  %xmm0, %xmm3
    addsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3

    # -s0 + 5*s1 + 2*s2
    movapd  %xmm9, %xmm14
    mulsd   C_5(%rip), %xmm14
    subsd   %xmm8, %xmm14
    movapd  %xmm10, %xmm15
    addsd   %xmm15, %xmm15
    addsd   %xmm15, %xmm14
    mulsd   %xmm14, %xmm0
    movapd  %xmm0, %xmm4            # left accumulator

    # 2*s1 + 5*s2 - s3
    movapd  %xmm9, %xmm14
    addsd   %xmm14, %xmm14
    movapd  %xmm10, %xmm15
    mulsd   C_5(%rip), %xmm15
    addsd   %xmm15, %xmm14
    subsd   %xmm11, %xmm14
    mulsd   %xmm14, %xmm1
    addsd   %xmm1, %xmm4

    # 11*s2 - 7*s3 + 2*s4
    movapd  %xmm10, %xmm14
    mulsd   C_11(%rip), %xmm14
    movapd  %xmm11, %xmm15
    mulsd   C_7(%rip), %xmm15
    subsd   %xmm15, %xmm14
    movapd  %xmm12, %xmm15
    addsd   %xmm15, %xmm15
    addsd   %xmm15, %xmm14
    mulsd   %xmm14, %xmm2
    addsd   %xmm2, %xmm4

    mulsd   C_6(%rip), %xmm3
    divsd   %xmm3, %xmm4            # unmixed left value

    # Mix with s2 using the flattening coefficient.
    movq    LOC_COEFF(%rbp), %rax
    movsd   (%rax,%r8,8), %xmm0     # coefficient a
    movsd   C_1(%rip), %xmm1
    subsd   %xmm0, %xmm1            # 1-a

    movapd  %xmm0, %xmm2
    mulsd   %xmm13, %xmm2
    movapd  %xmm1, %xmm3
    mulsd   %xmm10, %xmm3
    addsd   %xmm3, %xmm2
    movapd  %xmm2, %xmm13           # mixed right

    mulsd   %xmm4, %xmm0
    mulsd   %xmm10, %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm0, %xmm4            # mixed left

    # Monotonicity test.
    movapd  %xmm13, %xmm0
    subsd   %xmm10, %xmm0
    movapd  %xmm10, %xmm1
    subsd   %xmm4, %xmm1
    mulsd   %xmm1, %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jbe     .Lrec_force_cell

    movsd   %xmm4, 0(%rsi)
    movsd   %xmm13, 56(%rsi)
    jmp     .Lrec_var_advance

.Lrec_force_cell:
    movsd   %xmm10, 0(%rsi)
    movsd   %xmm10, 56(%rsi)

.Lrec_var_advance:
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %r9
    jnz     .Lrec_var_loop

    incq    %r8
    jmp     .Lrec_cell_loop

.Lrec_cells_done:
    # Density and pressure floors on both face states.
    movq    LOC_REC(%rbp), %rbx
    xorl    %r8d, %r8d
.Lclamp_loop:
    cmpq    LOC_NCELL(%rbp), %r8
    jge     .Lclamp_done

    movsd   0(%rbx), %xmm0
    maxsd   ARG_SD(%rbp), %xmm0
    movsd   %xmm0, 0(%rbx)

    movsd   56(%rbx), %xmm0
    maxsd   ARG_SD(%rbp), %xmm0
    movsd   %xmm0, 56(%rbx)

    movsd   32(%rbx), %xmm0
    maxsd   ARG_SP(%rbp), %xmm0
    movsd   %xmm0, 32(%rbx)

    movsd   88(%rbx), %xmm0
    maxsd   ARG_SP(%rbp), %xmm0
    movsd   %xmm0, 88(%rbx)

    addq    $112, %rbx
    incq    %r8
    jmp     .Lclamp_loop

.Lclamp_done:

    # ------------------------------------------------------------------
    # 3. Face Riemann solvers.
    # ------------------------------------------------------------------
    movq    LOC_REC(%rbp), %rdi
    addq    $56, %rdi               # right state of cell f-1
    movq    LOC_REC(%rbp), %rsi
    addq    $112, %rsi              # left state of cell f
    movq    %r14, %rbx              # &shock[f]
    xorl    %r8d, %r8d              # f = 0

.Lface_loop:
    # Vacuum/small-state test.
    movsd   0(%rdi), %xmm0
    minsd   0(%rsi), %xmm0
    minsd   32(%rdi), %xmm0
    minsd   32(%rsi), %xmm0
    comisd  ARG_TINY(%rbp), %xmm0
    jb      .Lzero_flux

    # Left conserved state and physical flux.
    movsd   0(%rdi), %xmm0          # rhoL
    movsd   %xmm0, L_RHO(%rbp)
    movsd   %xmm0, UL(%rbp)
    movsd   8(%rdi), %xmm1          # uL
    movsd   %xmm1, L_U(%rbp)
    movsd   32(%rdi), %xmm2         # pL
    movsd   %xmm2, L_P(%rbp)

    movsd   40(%rdi), %xmm3
    mulsd   %xmm2, %xmm3
    divsd   %xmm0, %xmm3
    sqrtsd  %xmm3, %xmm3
    movsd   %xmm3, L_A(%rbp)

    movapd  %xmm0, %xmm3
    mulsd   %xmm1, %xmm3            # rho*u
    movsd   %xmm3, UL+8(%rbp)
    movsd   %xmm3, FL(%rbp)
    mulsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, FL+8(%rbp)

    movsd   16(%rdi), %xmm4
    movapd  %xmm0, %xmm5
    mulsd   %xmm4, %xmm5
    movsd   %xmm5, UL+16(%rbp)
    movsd   UL+8(%rbp), %xmm3
    mulsd   %xmm4, %xmm3
    movsd   %xmm3, FL+16(%rbp)

    movsd   24(%rdi), %xmm4
    movapd  %xmm0, %xmm5
    mulsd   %xmm4, %xmm5
    movsd   %xmm5, UL+24(%rbp)
    movsd   UL+8(%rbp), %xmm3
    mulsd   %xmm4, %xmm3
    movsd   %xmm3, FL+24(%rbp)

    movsd   8(%rdi), %xmm4
    mulsd   %xmm4, %xmm4
    movsd   16(%rdi), %xmm5
    mulsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm4
    movsd   24(%rdi), %xmm5
    mulsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm4
    mulsd   %xmm0, %xmm4
    mulsd   C_HALF(%rip), %xmm4
    addsd   48(%rdi), %xmm4
    movsd   %xmm4, UL+32(%rbp)

    addsd   L_P(%rbp), %xmm4
    mulsd   L_U(%rbp), %xmm4
    movsd   %xmm4, FL+32(%rbp)

    # Right conserved state and physical flux.
    movsd   0(%rsi), %xmm0          # rhoR
    movsd   %xmm0, R_RHO(%rbp)
    movsd   %xmm0, UR(%rbp)
    movsd   8(%rsi), %xmm1          # uR
    movsd   %xmm1, R_U(%rbp)
    movsd   32(%rsi), %xmm2         # pR
    movsd   %xmm2, R_P(%rbp)

    movsd   40(%rsi), %xmm3
    mulsd   %xmm2, %xmm3
    divsd   %xmm0, %xmm3
    sqrtsd  %xmm3, %xmm3
    movsd   %xmm3, R_A(%rbp)

    movapd  %xmm0, %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, UR+8(%rbp)
    movsd   %xmm3, FR(%rbp)
    mulsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, FR+8(%rbp)

    movsd   16(%rsi), %xmm4
    movapd  %xmm0, %xmm5
    mulsd   %xmm4, %xmm5
    movsd   %xmm5, UR+16(%rbp)
    movsd   UR+8(%rbp), %xmm3
    mulsd   %xmm4, %xmm3
    movsd   %xmm3, FR+16(%rbp)

    movsd   24(%rsi), %xmm4
    movapd  %xmm0, %xmm5
    mulsd   %xmm4, %xmm5
    movsd   %xmm5, UR+24(%rbp)
    movsd   UR+8(%rbp), %xmm3
    mulsd   %xmm4, %xmm3
    movsd   %xmm3, FR+24(%rbp)

    movsd   8(%rsi), %xmm4
    mulsd   %xmm4, %xmm4
    movsd   16(%rsi), %xmm5
    mulsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm4
    movsd   24(%rsi), %xmm5
    mulsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm4
    mulsd   %xmm0, %xmm4
    mulsd   C_HALF(%rip), %xmm4
    addsd   48(%rsi), %xmm4
    movsd   %xmm4, UR+32(%rbp)

    addsd   R_P(%rbp), %xmm4
    mulsd   R_U(%rbp), %xmm4
    movsd   %xmm4, FR+32(%rbp)

    # Davis wave-speed estimates.
    movsd   L_U(%rbp), %xmm0
    subsd   L_A(%rbp), %xmm0
    movsd   R_U(%rbp), %xmm1
    subsd   R_A(%rbp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, V_SL(%rbp)

    movsd   L_U(%rbp), %xmm0
    addsd   L_A(%rbp), %xmm0
    movsd   R_U(%rbp), %xmm1
    addsd   R_A(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, V_SR(%rbp)

    cmpq    $0, ARG_HYBRID(%rbp)
    je      .Lhllc_entry
    movq    0(%rbx), %rax
    orq     8(%rbx), %rax
    testq   %rax, %rax
    je      .Lhllc_entry

    # Hybrid solver on a flagged face: HLL.
    movsd   V_SL(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      .Ltake_left_flux        # SL > 0

    movsd   V_SR(%rbp), %xmm0
    comisd  %xmm1, %xmm0
    jb      .Ltake_right_flux       # SR < 0

    movsd   V_SL(%rbp), %xmm4
    movsd   V_SR(%rbp), %xmm5
    movapd  %xmm5, %xmm6
    subsd   %xmm4, %xmm6            # SR-SL
    movapd  %xmm5, %xmm7
    mulsd   %xmm4, %xmm7            # SR*SL

    xorl    %r9d, %r9d
.Lhll_component_loop:
    movsd   FL(%rbp,%r9), %xmm0
    mulsd   %xmm5, %xmm0
    movsd   FR(%rbp,%r9), %xmm1
    mulsd   %xmm4, %xmm1
    subsd   %xmm1, %xmm0
    movsd   UR(%rbp,%r9), %xmm2
    subsd   UL(%rbp,%r9), %xmm2
    mulsd   %xmm7, %xmm2
    addsd   %xmm2, %xmm0
    divsd   %xmm6, %xmm0
    movsd   %xmm0, (%r15,%r9)
    addq    $8, %r9
    cmpq    $40, %r9
    jb      .Lhll_component_loop
    jmp     .Lviscosity

.Lhllc_entry:
    movsd   V_SL(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jae     .Ltake_left_flux        # SL >= 0

    movsd   V_SR(%rbp), %xmm0
    comisd  %xmm1, %xmm0
    jb      .Ltake_right_flux       # SR < 0

    # Contact speed and star pressure.
    movsd   V_SL(%rbp), %xmm0
    subsd   L_U(%rbp), %xmm0
    mulsd   L_RHO(%rbp), %xmm0
    movsd   %xmm0, V_ML(%rbp)

    movsd   V_SR(%rbp), %xmm0
    subsd   R_U(%rbp), %xmm0
    mulsd   R_RHO(%rbp), %xmm0
    movsd   %xmm0, V_MR(%rbp)

    mulsd   R_U(%rbp), %xmm0        # mR*uR
    movsd   V_ML(%rbp), %xmm1
    mulsd   L_U(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    addsd   L_P(%rbp), %xmm0
    subsd   R_P(%rbp), %xmm0
    movsd   V_MR(%rbp), %xmm2
    subsd   V_ML(%rbp), %xmm2
    divsd   %xmm2, %xmm0
    movsd   %xmm0, V_QS(%rbp)

    movsd   V_ML(%rbp), %xmm1
    movsd   %xmm0, %xmm2
    subsd   L_U(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   L_P(%rbp), %xmm1
    movsd   %xmm1, V_PS(%rbp)

    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jae     .Lhllc_left_side

    # Right star state, S = SR.
    movsd   V_SR(%rbp), %xmm0
    movsd   %xmm0, V_S(%rbp)
    movq    %rsi, %rax
    leaq    UR(%rbp), %r10
    leaq    FR(%rbp), %r11
    jmp     .Lhllc_make_star

.Lhllc_left_side:
    movsd   V_SL(%rbp), %xmm0
    movsd   %xmm0, V_S(%rbp)
    movq    %rdi, %rax
    leaq    UL(%rbp), %r10
    leaq    FL(%rbp), %r11

.Lhllc_make_star:
    # rax = selected primitive state, r10 = selected U, r11 = selected F.
    movsd   8(%rax), %xmm1          # u
    movsd   V_S(%rbp), %xmm0
    movapd  %xmm0, %xmm2
    subsd   %xmm1, %xmm2            # k = S-u
    movapd  %xmm0, %xmm3
    subsd   V_QS(%rbp), %xmm3       # d = S-qs

    movsd   0(%rax), %xmm4
    mulsd   %xmm2, %xmm4
    divsd   %xmm3, %xmm4
    movsd   %xmm4, ST(%rbp)         # rho*k/d

    movapd  %xmm4, %xmm5
    mulsd   V_QS(%rbp), %xmm5
    movsd   %xmm5, ST+8(%rbp)

    movapd  %xmm4, %xmm5
    mulsd   16(%rax), %xmm5
    movsd   %xmm5, ST+16(%rbp)

    movapd  %xmm4, %xmm5
    mulsd   24(%rax), %xmm5
    movsd   %xmm5, ST+24(%rbp)

    movsd   32(%r10), %xmm5         # selected conserved energy
    mulsd   %xmm2, %xmm5
    movsd   V_PS(%rbp), %xmm6
    mulsd   V_QS(%rbp), %xmm6
    addsd   %xmm6, %xmm5
    movsd   32(%rax), %xmm6
    mulsd   8(%rax), %xmm6
    subsd   %xmm6, %xmm5
    divsd   %xmm3, %xmm5
    movsd   %xmm5, ST+32(%rbp)

    movsd   V_S(%rbp), %xmm2
    xorl    %r9d, %r9d
.Lhllc_flux_loop:
    movsd   (%r11,%r9), %xmm0
    movsd   ST(%rbp,%r9), %xmm1
    subsd   (%r10,%r9), %xmm1
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r15,%r9)
    addq    $8, %r9
    cmpq    $40, %r9
    jb      .Lhllc_flux_loop
    jmp     .Lviscosity

.Ltake_left_flux:
    leaq    FL(%rbp), %r11
    jmp     .Lcopy_flux

.Ltake_right_flux:
    leaq    FR(%rbp), %r11

.Lcopy_flux:
    xorl    %r9d, %r9d
.Lcopy_flux_loop:
    movsd   (%r11,%r9), %xmm0
    movsd   %xmm0, (%r15,%r9)
    addq    $8, %r9
    cmpq    $40, %r9
    jb      .Lcopy_flux_loop
    jmp     .Lviscosity

.Lzero_flux:
    pxor    %xmm0, %xmm0
    movsd   %xmm0, 0(%r15)
    movsd   %xmm0, 8(%r15)
    movsd   %xmm0, 16(%r15)
    movsd   %xmm0, 24(%r15)
    movsd   %xmm0, 32(%r15)

    # ------------------------------------------------------------------
    # 4. Artificial viscosity, using original cell-centered q values.
    # ------------------------------------------------------------------
.Lviscosity:
    movsd   ARG_CVISC(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je      .Lface_advance

    leaq    2(%r8), %rax
    imulq   $56, %rax, %rax
    leaq    (%r13,%rax), %r9        # cell A = f-1
    leaq    56(%r9), %r10           # cell B = f

    movsd   8(%r9), %xmm0
    subsd   8(%r10), %xmm0
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    mulsd   ARG_CVISC(%rbp), %xmm0
    movsd   %xmm0, LOC_NU(%rbp)

    # Mass.
    movsd   0(%r9), %xmm1
    subsd   0(%r10), %xmm1
    mulsd   LOC_NU(%rbp), %xmm1
    addsd   0(%r15), %xmm1
    movsd   %xmm1, 0(%r15)

    # X momentum.
    movsd   0(%r9), %xmm1
    mulsd   8(%r9), %xmm1
    movsd   0(%r10), %xmm2
    mulsd   8(%r10), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   LOC_NU(%rbp), %xmm1
    addsd   8(%r15), %xmm1
    movsd   %xmm1, 8(%r15)

    # Y momentum.
    movsd   0(%r9), %xmm1
    mulsd   16(%r9), %xmm1
    movsd   0(%r10), %xmm2
    mulsd   16(%r10), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   LOC_NU(%rbp), %xmm1
    addsd   16(%r15), %xmm1
    movsd   %xmm1, 16(%r15)

    # Z momentum.
    movsd   0(%r9), %xmm1
    mulsd   24(%r9), %xmm1
    movsd   0(%r10), %xmm2
    mulsd   24(%r10), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   LOC_NU(%rbp), %xmm1
    addsd   24(%r15), %xmm1
    movsd   %xmm1, 24(%r15)

    # Conserved energy difference.
    movsd   8(%r9), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   16(%r9), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   24(%r9), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    mulsd   0(%r9), %xmm1
    mulsd   C_HALF(%rip), %xmm1
    addsd   48(%r9), %xmm1

    movsd   8(%r10), %xmm3
    mulsd   %xmm3, %xmm3
    movsd   16(%r10), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm3
    movsd   24(%r10), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm3
    mulsd   0(%r10), %xmm3
    mulsd   C_HALF(%rip), %xmm3
    addsd   48(%r10), %xmm3

    subsd   %xmm3, %xmm1
    mulsd   LOC_NU(%rbp), %xmm1
    addsd   32(%r15), %xmm1
    movsd   %xmm1, 32(%r15)

.Lface_advance:
    addq    $112, %rdi
    addq    $112, %rsi
    addq    $8, %rbx
    addq    $40, %r15
    incq    %r8
    cmpq    %r12, %r8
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

    .section .rodata
    .align 16
C_ABS:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
C_EPS99:
    .double 1.0e-99
C_EPS36:
    .double 1.0e-36
C_1:
    .double 1.0
C_01:
    .double 0.1
C_03:
    .double 0.3
C_06:
    .double 0.6
C_085:
    .double 0.85
C_010:
    .double 0.10
C_075:
    .double 0.75
C_HALF:
    .double 0.5
C_QUARTER:
    .double 0.25
C_13_12:
    .double 1.083333333333333333333333333333
C_3:
    .double 3.0
C_4:
    .double 4.0
C_5:
    .double 5.0
C_6:
    .double 6.0
C_7:
    .double 7.0
C_11:
    .double 11.0

    .section .note.GNU-stack,"",@progbits
