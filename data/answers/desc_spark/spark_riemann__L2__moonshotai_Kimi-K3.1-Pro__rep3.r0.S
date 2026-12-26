    .section .rodata
    .p2align 3
.LC_half:
    .double 0.5

    .text
    .equ OFF_SL,     -16
    .equ OFF_SR,     -24
    .equ OFF_QSTAR,  -32
    .equ OFF_PSTAR,  -40
    .equ OFF_NL,     -48
    .equ OFF_NR,     -56
    .equ OFF_DL,     -64
    .equ OFF_DR,     -72
    .equ OFF_EL,     -80
    .equ OFF_ER,     -88
    .equ OFF_RSTAR,  -96
    .equ OFF_HPROD, -104
    .equ OFF_HDEN,  -112

    .equ OFF_UL_M,  -160
    .equ OFF_UL_X,  -152
    .equ OFF_UL_Y,  -144
    .equ OFF_UL_Z,  -136
    .equ OFF_UL_E,  -128

    .equ OFF_UR_M,  -240
    .equ OFF_UR_X,  -232
    .equ OFF_UR_Y,  -224
    .equ OFF_UR_Z,  -216
    .equ OFF_UR_E,  -208

    .equ OFF_FL_M,  -320
    .equ OFF_FL_X,  -312
    .equ OFF_FL_Y,  -304
    .equ OFF_FL_Z,  -296
    .equ OFF_FL_E,  -288

    .equ OFF_FR_M,  -400
    .equ OFF_FR_X,  -392
    .equ OFF_FR_Y,  -384
    .equ OFF_FR_Z,  -376
    .equ OFF_FR_E,  -368

    .p2align 4
    .globl spark_riemann
    .type spark_riemann, @function
spark_riemann:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $512, %rsp

    # Preserve tiny across the loop.  The first right state is qm cell 0.
    movsd   %xmm0, %xmm15
    addq    $56, %rsi
    incq    %rdi                    # number of faces = n + 1

.Lface_loop:
    # Densities and pressures are positive by contract, so the rare-state
    # test reduces to a comparison against tiny.
    movsd   0(%rdx), %xmm0
    ucomisd %xmm15, %xmm0
    jb      .Lzero_flux
    movsd   32(%rdx), %xmm0
    ucomisd %xmm15, %xmm0
    jb      .Lzero_flux
    movsd   0(%rsi), %xmm0
    ucomisd %xmm15, %xmm0
    jb      .Lzero_flux
    movsd   32(%rsi), %xmm0
    ucomisd %xmm15, %xmm0
    jb      .Lzero_flux

    # Sound speeds and the two HLL wave-speed estimates.
    movsd   40(%rdx), %xmm0
    mulsd   32(%rdx), %xmm0
    divsd   0(%rdx), %xmm0
    sqrtsd  %xmm0, %xmm0
    movapd  %xmm0, %xmm14           # c_L

    movsd   40(%rsi), %xmm1
    mulsd   32(%rsi), %xmm1
    divsd   0(%rsi), %xmm1
    sqrtsd  %xmm1, %xmm1            # c_R

    movsd   8(%rdx), %xmm2
    movsd   %xmm2, %xmm3
    subsd   %xmm14, %xmm2           # u_L - c_L
    addsd   %xmm14, %xmm3           # u_L + c_L

    movsd   8(%rsi), %xmm4
    movsd   %xmm4, %xmm5
    subsd   %xmm1, %xmm4            # u_R - c_R
    addsd   %xmm1, %xmm5            # u_R + c_R

    minsd   %xmm4, %xmm2
    maxsd   %xmm5, %xmm3
    movsd   %xmm2, OFF_SL(%rbp)
    movsd   %xmm3, OFF_SR(%rbp)

    # Construct U_L and F_L.
    movsd   0(%rdx), %xmm0          # rho_L
    movsd   8(%rdx), %xmm1          # u_L
    movsd   %xmm0, OFF_UL_M(%rbp)

    movsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm2            # rho_L u_L
    movsd   %xmm2, OFF_UL_X(%rbp)
    movsd   %xmm2, OFF_FL_M(%rbp)

    movsd   16(%rdx), %xmm3         # v_L
    movsd   %xmm0, %xmm4
    mulsd   %xmm3, %xmm4
    movsd   %xmm4, OFF_UL_Y(%rbp)

    movsd   24(%rdx), %xmm5         # w_L
    movsd   %xmm0, %xmm4
    mulsd   %xmm5, %xmm4
    movsd   %xmm4, OFF_UL_Z(%rbp)

    movsd   %xmm1, %xmm4
    mulsd   %xmm1, %xmm4
    movsd   %xmm3, %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm4
    movsd   %xmm5, %xmm6
    mulsd   %xmm5, %xmm6
    addsd   %xmm6, %xmm4
    mulsd   %xmm0, %xmm4
    mulsd   .LC_half(%rip), %xmm4
    addsd   48(%rdx), %xmm4         # E_L
    movsd   %xmm4, OFF_UL_E(%rbp)
    movsd   %xmm4, OFF_EL(%rbp)

    movsd   %xmm2, %xmm6
    mulsd   %xmm1, %xmm6
    addsd   32(%rdx), %xmm6
    movsd   %xmm6, OFF_FL_X(%rbp)

    movsd   %xmm2, %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm6, OFF_FL_Y(%rbp)

    movsd   %xmm2, %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, OFF_FL_Z(%rbp)

    addsd   32(%rdx), %xmm4
    mulsd   %xmm1, %xmm4
    movsd   %xmm4, OFF_FL_E(%rbp)

    # Construct U_R and F_R.
    movsd   0(%rsi), %xmm0          # rho_R
    movsd   8(%rsi), %xmm1          # u_R
    movsd   %xmm0, OFF_UR_M(%rbp)

    movsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm2            # rho_R u_R
    movsd   %xmm2, OFF_UR_X(%rbp)
    movsd   %xmm2, OFF_FR_M(%rbp)

    movsd   16(%rsi), %xmm3         # v_R
    movsd   %xmm0, %xmm4
    mulsd   %xmm3, %xmm4
    movsd   %xmm4, OFF_UR_Y(%rbp)

    movsd   24(%rsi), %xmm5         # w_R
    movsd   %xmm0, %xmm4
    mulsd   %xmm5, %xmm4
    movsd   %xmm4, OFF_UR_Z(%rbp)

    movsd   %xmm1, %xmm4
    mulsd   %xmm1, %xmm4
    movsd   %xmm3, %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm4
    movsd   %xmm5, %xmm6
    mulsd   %xmm5, %xmm6
    addsd   %xmm6, %xmm4
    mulsd   %xmm0, %xmm4
    mulsd   .LC_half(%rip), %xmm4
    addsd   48(%rsi), %xmm4         # E_R
    movsd   %xmm4, OFF_UR_E(%rbp)
    movsd   %xmm4, OFF_ER(%rbp)

    movsd   %xmm2, %xmm6
    mulsd   %xmm1, %xmm6
    addsd   32(%rsi), %xmm6
    movsd   %xmm6, OFF_FR_X(%rbp)

    movsd   %xmm2, %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm6, OFF_FR_Y(%rbp)

    movsd   %xmm2, %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, OFF_FR_Z(%rbp)

    addsd   32(%rsi), %xmm4
    mulsd   %xmm1, %xmm4
    movsd   %xmm4, OFF_FR_E(%rbp)

    # Select HLLC or HLLE for this face.
    testq   %r8, %r8
    je      .Lhllc
    cmpq    $0, 0(%rcx)             # shock flag of cell f-1
    jne     .Lhlle
    cmpq    $0, 8(%rcx)             # shock flag of cell f
    jne     .Lhlle

.Lhllc:
    pxor    %xmm0, %xmm0
    movsd   OFF_SL(%rbp), %xmm1
    ucomisd %xmm0, %xmm1
    jae     .Lcopy_FL               # S_L >= 0

    # N_L, N_R and q*.
    movsd   OFF_SL(%rbp), %xmm0
    subsd   8(%rdx), %xmm0
    movsd   %xmm0, OFF_NL(%rbp)

    movsd   OFF_SR(%rbp), %xmm1
    subsd   8(%rsi), %xmm1
    movsd   %xmm1, OFF_NR(%rbp)

    movsd   OFF_UR_X(%rbp), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   OFF_UL_X(%rbp), %xmm3
    mulsd   %xmm0, %xmm3
    subsd   %xmm3, %xmm2
    addsd   32(%rdx), %xmm2
    subsd   32(%rsi), %xmm2

    movsd   0(%rsi), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   0(%rdx), %xmm4
    mulsd   %xmm0, %xmm4
    subsd   %xmm4, %xmm3
    divsd   %xmm3, %xmm2
    movsd   %xmm2, OFF_QSTAR(%rbp)

    # p* = rho_L N_L (q* - u_L) + p_L.
    movsd   OFF_NL(%rbp), %xmm0
    mulsd   0(%rdx), %xmm0
    movsd   %xmm2, %xmm1
    subsd   8(%rdx), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   32(%rdx), %xmm0
    movsd   %xmm0, OFF_PSTAR(%rbp)

    movsd   OFF_SL(%rbp), %xmm0
    subsd   %xmm2, %xmm0
    movsd   %xmm0, OFF_DL(%rbp)
    movsd   OFF_SR(%rbp), %xmm0
    subsd   %xmm2, %xmm0
    movsd   %xmm0, OFF_DR(%rbp)

    pxor    %xmm0, %xmm0
    ucomisd %xmm0, %xmm2
    jae     .Lhllc_left_star         # q* >= 0

    movsd   OFF_SR(%rbp), %xmm1
    ucomisd %xmm0, %xmm1
    jae     .Lhllc_right_star        # q* < 0 and S_R >= 0
    jmp     .Lcopy_FR

.Lhllc_left_star:
    # rho*_L = rho_L N_L / D_L.
    movsd   0(%rdx), %xmm0
    mulsd   OFF_NL(%rbp), %xmm0
    divsd   OFF_DL(%rbp), %xmm0
    movsd   %xmm0, OFF_RSTAR(%rbp)

    # Mass component.
    subsd   OFF_UL_M(%rbp), %xmm0
    mulsd   OFF_SL(%rbp), %xmm0
    addsd   OFF_FL_M(%rbp), %xmm0
    movsd   %xmm0, 0(%r9)

    # x-momentum component: rho*_L q*.
    movsd   OFF_RSTAR(%rbp), %xmm0
    mulsd   OFF_QSTAR(%rbp), %xmm0
    subsd   OFF_UL_X(%rbp), %xmm0
    mulsd   OFF_SL(%rbp), %xmm0
    addsd   OFF_FL_X(%rbp), %xmm0
    movsd   %xmm0, 8(%r9)

    # y-momentum component.
    movsd   OFF_UL_Y(%rbp), %xmm0
    mulsd   OFF_NL(%rbp), %xmm0
    divsd   OFF_DL(%rbp), %xmm0
    subsd   OFF_UL_Y(%rbp), %xmm0
    mulsd   OFF_SL(%rbp), %xmm0
    addsd   OFF_FL_Y(%rbp), %xmm0
    movsd   %xmm0, 16(%r9)

    # z-momentum component.
    movsd   OFF_UL_Z(%rbp), %xmm0
    mulsd   OFF_NL(%rbp), %xmm0
    divsd   OFF_DL(%rbp), %xmm0
    subsd   OFF_UL_Z(%rbp), %xmm0
    mulsd   OFF_SL(%rbp), %xmm0
    addsd   OFF_FL_Z(%rbp), %xmm0
    movsd   %xmm0, 24(%r9)

    # Energy component.
    movsd   OFF_EL(%rbp), %xmm0
    mulsd   OFF_NL(%rbp), %xmm0
    movsd   OFF_PSTAR(%rbp), %xmm1
    mulsd   OFF_QSTAR(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   32(%rdx), %xmm1
    mulsd   8(%rdx), %xmm1
    subsd   %xmm1, %xmm0
    divsd   OFF_DL(%rbp), %xmm0
    subsd   OFF_UL_E(%rbp), %xmm0
    mulsd   OFF_SL(%rbp), %xmm0
    addsd   OFF_FL_E(%rbp), %xmm0
    movsd   %xmm0, 32(%r9)
    jmp     .Lnext_face

.Lhllc_right_star:
    # rho*_R = rho_R N_R / D_R.
    movsd   0(%rsi), %xmm0
    mulsd   OFF_NR(%rbp), %xmm0
    divsd   OFF_DR(%rbp), %xmm0
    movsd   %xmm0, OFF_RSTAR(%rbp)

    # Mass component.
    subsd   OFF_UR_M(%rbp), %xmm0
    mulsd   OFF_SR(%rbp), %xmm0
    addsd   OFF_FR_M(%rbp), %xmm0
    movsd   %xmm0, 0(%r9)

    # x-momentum component: rho*_R q*.
    movsd   OFF_RSTAR(%rbp), %xmm0
    mulsd   OFF_QSTAR(%rbp), %xmm0
    subsd   OFF_UR_X(%rbp), %xmm0
    mulsd   OFF_SR(%rbp), %xmm0
    addsd   OFF_FR_X(%rbp), %xmm0
    movsd   %xmm0, 8(%r9)

    # y-momentum component.
    movsd   OFF_UR_Y(%rbp), %xmm0
    mulsd   OFF_NR(%rbp), %xmm0
    divsd   OFF_DR(%rbp), %xmm0
    subsd   OFF_UR_Y(%rbp), %xmm0
    mulsd   OFF_SR(%rbp), %xmm0
    addsd   OFF_FR_Y(%rbp), %xmm0
    movsd   %xmm0, 16(%r9)

    # z-momentum component.
    movsd   OFF_UR_Z(%rbp), %xmm0
    mulsd   OFF_NR(%rbp), %xmm0
    divsd   OFF_DR(%rbp), %xmm0
    subsd   OFF_UR_Z(%rbp), %xmm0
    mulsd   OFF_SR(%rbp), %xmm0
    addsd   OFF_FR_Z(%rbp), %xmm0
    movsd   %xmm0, 24(%r9)

    # Energy component.
    movsd   OFF_ER(%rbp), %xmm0
    mulsd   OFF_NR(%rbp), %xmm0
    movsd   OFF_PSTAR(%rbp), %xmm1
    mulsd   OFF_QSTAR(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   32(%rsi), %xmm1
    mulsd   8(%rsi), %xmm1
    subsd   %xmm1, %xmm0
    divsd   OFF_DR(%rbp), %xmm0
    subsd   OFF_UR_E(%rbp), %xmm0
    mulsd   OFF_SR(%rbp), %xmm0
    addsd   OFF_FR_E(%rbp), %xmm0
    movsd   %xmm0, 32(%r9)
    jmp     .Lnext_face

.Lhlle:
    pxor    %xmm1, %xmm1
    movsd   OFF_SL(%rbp), %xmm0
    ucomisd %xmm1, %xmm0
    ja      .Lcopy_FL               # S_L > 0

    movsd   OFF_SR(%rbp), %xmm0
    ucomisd %xmm1, %xmm0
    jb      .Lcopy_FR               # S_L <= 0 and S_R < 0

    movsd   OFF_SR(%rbp), %xmm0
    mulsd   OFF_SL(%rbp), %xmm0
    movsd   %xmm0, OFF_HPROD(%rbp)
    movsd   OFF_SR(%rbp), %xmm0
    subsd   OFF_SL(%rbp), %xmm0
    movsd   %xmm0, OFF_HDEN(%rbp)

    # HLLE mass component.
    movsd   OFF_SR(%rbp), %xmm0
    mulsd   OFF_FL_M(%rbp), %xmm0
    movsd   OFF_SL(%rbp), %xmm1
    mulsd   OFF_FR_M(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   OFF_UR_M(%rbp), %xmm1
    subsd   OFF_UL_M(%rbp), %xmm1
    mulsd   OFF_HPROD(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    divsd   OFF_HDEN(%rbp), %xmm0
    movsd   %xmm0, 0(%r9)

    # HLLE x-momentum component.
    movsd   OFF_SR(%rbp), %xmm0
    mulsd   OFF_FL_X(%rbp), %xmm0
    movsd   OFF_SL(%rbp), %xmm1
    mulsd   OFF_FR_X(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   OFF_UR_X(%rbp), %xmm1
    subsd   OFF_UL_X(%rbp), %xmm1
    mulsd   OFF_HPROD(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    divsd   OFF_HDEN(%rbp), %xmm0
    movsd   %xmm0, 8(%r9)

    # HLLE y-momentum component.
    movsd   OFF_SR(%rbp), %xmm0
    mulsd   OFF_FL_Y(%rbp), %xmm0
    movsd   OFF_SL(%rbp), %xmm1
    mulsd   OFF_FR_Y(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   OFF_UR_Y(%rbp), %xmm1
    subsd   OFF_UL_Y(%rbp), %xmm1
    mulsd   OFF_HPROD(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    divsd   OFF_HDEN(%rbp), %xmm0
    movsd   %xmm0, 16(%r9)

    # HLLE z-momentum component.
    movsd   OFF_SR(%rbp), %xmm0
    mulsd   OFF_FL_Z(%rbp), %xmm0
    movsd   OFF_SL(%rbp), %xmm1
    mulsd   OFF_FR_Z(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   OFF_UR_Z(%rbp), %xmm1
    subsd   OFF_UL_Z(%rbp), %xmm1
    mulsd   OFF_HPROD(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    divsd   OFF_HDEN(%rbp), %xmm0
    movsd   %xmm0, 24(%r9)

    # HLLE energy component.
    movsd   OFF_SR(%rbp), %xmm0
    mulsd   OFF_FL_E(%rbp), %xmm0
    movsd   OFF_SL(%rbp), %xmm1
    mulsd   OFF_FR_E(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   OFF_UR_E(%rbp), %xmm1
    subsd   OFF_UL_E(%rbp), %xmm1
    mulsd   OFF_HPROD(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    divsd   OFF_HDEN(%rbp), %xmm0
    movsd   %xmm0, 32(%r9)
    jmp     .Lnext_face

.Lcopy_FL:
    movups  OFF_FL_M(%rbp), %xmm0
    movups  %xmm0, 0(%r9)
    movups  OFF_FL_Y(%rbp), %xmm0
    movups  %xmm0, 16(%r9)
    movsd   OFF_FL_E(%rbp), %xmm0
    movsd   %xmm0, 32(%r9)
    jmp     .Lnext_face

.Lcopy_FR:
    movups  OFF_FR_M(%rbp), %xmm0
    movups  %xmm0, 0(%r9)
    movups  OFF_FR_Y(%rbp), %xmm0
    movups  %xmm0, 16(%r9)
    movsd   OFF_FR_E(%rbp), %xmm0
    movsd   %xmm0, 32(%r9)
    jmp     .Lnext_face

.Lzero_flux:
    pxor    %xmm0, %xmm0
    movups  %xmm0, 0(%r9)
    movups  %xmm0, 16(%r9)
    movsd   %xmm0, 32(%r9)

.Lnext_face:
    addq    $56, %rdx
    addq    $56, %rsi
    addq    $8, %rcx
    addq    $40, %r9
    decq    %rdi
    jne     .Lface_loop

    addq    $512, %rsp
    popq    %rbp
    ret

    .size spark_riemann, .-spark_riemann
    .section .note.GNU-stack,"",@progbits
