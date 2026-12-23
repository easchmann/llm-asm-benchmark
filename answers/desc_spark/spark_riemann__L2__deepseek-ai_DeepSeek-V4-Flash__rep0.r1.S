.text
.globl spark_riemann
spark_riemann:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $96, %rsp

    # Arguments:
    # rdi = n, rsi = qm, rdx = qp, rcx = shock
    # r8 = hybrid, r9 = tiny, xmm0 = tiny (IEEE double)
    # 16(%rbp) = flux

    movq %rdi, %r15        # n
    movq %rsi, %r12        # qm
    movq %rdx, %r13        # qp
    movq %rcx, %r14        # shock
    movq %r8, %rbx         # hybrid
    movsd %xmm0, -8(%rbp)  # tiny

    movq 16(%rbp), %r11    # flux

    xorq %r10, %r10        # f = 0
.Lface_loop:
    cmpq %r15, %r10
    jg .Ldone

    # left cell index = f-1 (original indexing)
    movq %r10, %rax
    decq %rax

    # qp of cell f-1: qp[7*(f-1+1)] = qp[7*f]
    leaq (%rax,%rax,2), %rcx
    leaq (%rcx,%rcx,2), %rcx
    leaq (%r13,%rcx,8), %r8

    # qm of cell f: qm[7*(f+1)]
    movq %r10, %rcx
    incq %rcx
    leaq (%rcx,%rcx,2), %rcx
    leaq (%rcx,%rcx,2), %rcx
    leaq (%r12,%rcx,8), %r9

    # Load left state
    movsd 0(%r8), %xmm0    # rho_L
    movsd 8(%r8), %xmm1    # u_L
    movsd 16(%r8), %xmm2   # v_L
    movsd 24(%r8), %xmm3   # w_L
    movsd 32(%r8), %xmm4   # p_L
    movsd 40(%r8), %xmm5   # gamma_L
    movsd 48(%r8), %xmm6   # eps_L

    # Load right state
    movsd 0(%r9), %xmm10   # rho_R
    movsd 8(%r9), %xmm11   # u_R
    movsd 16(%r9), %xmm12  # v_R
    movsd 24(%r9), %xmm13  # w_R
    movsd 32(%r9), %xmm14  # p_R
    movsd 40(%r9), %xmm15  # gamma_R
    movsd 48(%r9), %xmm7   # eps_R

    # Check tiny / positivity
    movsd -8(%rbp), %xmm8
    ucomisd %xmm8, %xmm0
    jb .Lzero_flux
    ucomisd %xmm8, %xmm10
    jb .Lzero_flux
    ucomisd %xmm8, %xmm4
    jb .Lzero_flux
    ucomisd %xmm8, %xmm14
    jb .Lzero_flux

    xorpd %xmm9, %xmm9
    ucomisd %xmm9, %xmm0
    jbe .Lzero_flux
    ucomisd %xmm9, %xmm10
    jbe .Lzero_flux
    ucomisd %xmm9, %xmm4
    jbe .Lzero_flux
    ucomisd %xmm9, %xmm14
    jbe .Lzero_flux

    # c_L = sqrt(gamma_L * p_L / rho_L)
    mulsd %xmm5, %xmm4
    divsd %xmm0, %xmm4
    sqrtsd %xmm4, %xmm4

    # c_R = sqrt(gamma_R * p_R / rho_R)
    mulsd %xmm15, %xmm14
    divsd %xmm10, %xmm14
    sqrtsd %xmm14, %xmm14

    # S_L = min(u_L - c_L, u_R - c_R)
    movsd %xmm1, %xmm20
    subsd %xmm4, %xmm20
    movsd %xmm11, %xmm21
    subsd %xmm14, %xmm21
    minsd %xmm21, %xmm20   # S_L in xmm20

    # S_R = max(u_L + c_L, u_R + c_R)
    movsd %xmm1, %xmm21
    addsd %xmm4, %xmm21
    movsd %xmm11, %xmm22
    addsd %xmm14, %xmm22
    maxsd %xmm22, %xmm21   # S_R in xmm21

    # E_L = 0.5*rho_L*(u_L^2+v_L^2+w_L^2) + eps_L
    movsd %xmm1, %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm2, %xmm5
    mulsd %xmm2, %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm3, %xmm5
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm4
    mulsd %xmm0, %xmm4
    movsd .Lhalf(%rip), %xmm5
    mulsd %xmm5, %xmm4
    addsd %xmm6, %xmm4
    movsd %xmm4, -16(%rbp)   # E_L

    # E_R = 0.5*rho_R*(u_R^2+v_R^2+w_R^2) + eps_R
    movsd %xmm11, %xmm4
    mulsd %xmm11, %xmm4
    movsd %xmm12, %xmm5
    mulsd %xmm12, %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm13, %xmm5
    mulsd %xmm13, %xmm5
    addsd %xmm5, %xmm4
    mulsd %xmm10, %xmm4
    mulsd .Lhalf(%rip), %xmm4
    addsd %xmm7, %xmm4
    movsd %xmm4, -24(%rbp)   # E_R

    # Decide HLLC vs HLLE
    testq %rbx, %rbx
    jz .Ldo_hllc

    # shock[f-1] != 0 or shock[f] != 0 -> HLLE
    movq %r10, %rax
    decq %rax
    movq (%r14,%rax,8), %rax
    testq %rax, %rax
    jnz .Ldo_hlle
    movq %r10, %rax
    movq (%r14,%rax,8), %rax
    testq %rax, %rax
    jnz .Ldo_hlle

.Ldo_hllc:
    # q* = (rho_R*u_R*(S_R-u_R) - rho_L*u_L*(S_L-u_L) + p_L - p_R)
    #      / (rho_R*(S_R-u_R) - rho_L*(S_L-u_L))
    movsd %xmm21, %xmm4
    subsd %xmm11, %xmm4
    mulsd %xmm10, %xmm4
    mulsd %xmm11, %xmm4

    movsd %xmm20, %xmm5
    subsd %xmm1, %xmm5
    mulsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5

    subsd %xmm5, %xmm4
    addsd 32(%r8), %xmm4
    subsd 32(%r9), %xmm4

    movsd %xmm21, %xmm5
    subsd %xmm11, %xmm5
    mulsd %xmm10, %xmm5
    movsd %xmm20, %xmm6
    subsd %xmm1, %xmm6
    mulsd %xmm0, %xmm6
    subsd %xmm6, %xmm5

    divsd %xmm5, %xmm4     # q* in xmm4
    movsd %xmm4, -32(%rbp)

    # branch on S_L >= 0
    xorpd %xmm5, %xmm5
    ucomisd %xmm5, %xmm20
    jae .Lhllc_Fl

    # S_L < 0 and q* >= 0
    ucomisd %xmm5, %xmm4
    jae .Lhllc_Fl_SL

    # q* < 0 and S_R >= 0
    ucomisd %xmm5, %xmm21
    jae .Lhllc_Fr_SR

    # else F_R
    jmp .Lhllc_Fr

.Lhllc_Fl:
    # flux = F_L
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, 0(%r11)

    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    mulsd %xmm1, %xmm5
    addsd 32(%r8), %xmm5
    movsd %xmm5, 8(%r11)

    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    mulsd %xmm2, %xmm5
    movsd %xmm5, 16(%r11)

    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm5, 24(%r11)

    movsd -16(%rbp), %xmm5
    addsd 32(%r8), %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, 32(%r11)
    jmp .Lnext_face

.Lhllc_Fl_SL:
    # F_L + S_L*(U*_L - U_L)
    movsd -32(%rbp), %xmm4   # q*
    movsd %xmm20, %xmm5
    subsd %xmm1, %xmm5       # N_L
    movsd %xmm20, %xmm6
    subsd %xmm4, %xmm6       # D_L
    movsd %xmm0, %xmm7
    mulsd %xmm5, %xmm7
    divsd %xmm6, %xmm7       # U*_L[0]

    # p* = rho_L*N_L*(q*-u_L) + p_L
    movsd %xmm0, %xmm8
    mulsd %xmm5, %xmm8
    movsd %xmm4, %xmm9
    subsd %xmm1, %xmm9
    mulsd %xmm8, %xmm9
    addsd 32(%r8), %xmm9     # p* in xmm9

    # U*_L[1] = U*_L[0]*q*
    movsd %xmm7, %xmm10
    mulsd %xmm4, %xmm10

    # U*_L[2] = rho_L*v_L*N_L/D_L
    movsd %xmm0, %xmm11
    mulsd %xmm5, %xmm11
    divsd %xmm6, %xmm11
    mulsd %xmm2, %xmm11

    # U*_L[3] = rho_L*w_L*N_L/D_L
    movsd %xmm0, %xmm12
    mulsd %xmm5, %xmm12
    divsd %xmm6, %xmm12
    mulsd %xmm3, %xmm12

    # U*_L[4] = (E_L*N_L + p*q* - p_L*u_L)/D_L
    movsd -16(%rbp), %xmm13
    mulsd %xmm5, %xmm13
    mulsd %xmm4, %xmm9
    addsd %xmm9, %xmm13
    movsd 32(%r8), %xmm14
    mulsd %xmm1, %xmm14
    subsd %xmm14, %xmm13
    divsd %xmm6, %xmm13

    # U_L
    movsd %xmm0, %xmm14
    movsd %xmm0, %xmm15
    mulsd %xmm1, %xmm15
    movsd %xmm0, %xmm30
    mulsd %xmm2, %xmm30
    movsd %xmm0, %xmm31
    mulsd %xmm3, %xmm31
    movsd -16(%rbp), %xmm32   # U_L[4]

    # F_L
    movsd %xmm0, %xmm33
    mulsd %xmm1, %xmm33       # F1_L
    movsd %xmm0, %xmm34
    mulsd %xmm1, %xmm34
    mulsd %xmm1, %xmm34
    addsd 32(%r8), %xmm34     # F2_L
    movsd %xmm0, %xmm35
    mulsd %xmm1, %xmm35
    mulsd %xmm2, %xmm35       # F3_L
    movsd %xmm0, %xmm36
    mulsd %xmm1, %xmm36
    mulsd %xmm3, %xmm36       # F4_L
    movsd -16(%rbp), %xmm37
    addsd 32(%r8), %xmm37
    mulsd %xmm1, %xmm37       # F5_L

    # flux comp 0
    movsd %xmm20, %xmm38
    movsd %xmm7, %xmm39
    subsd %xmm14, %xmm39
    mulsd %xmm38, %xmm39
    addsd %xmm33, %xmm39
    movsd %xmm39, 0(%r11)

    # comp 1
    movsd %xmm10, %xmm39
    subsd %xmm15, %xmm39
    mulsd %xmm38, %xmm39
    addsd %xmm34, %xmm39
    movsd %xmm39, 8(%r11)

    # comp 2
    movsd %xmm11, %xmm39
    subsd %xmm30, %xmm39
    mulsd %xmm38, %xmm39
    addsd %xmm35, %xmm39
    movsd %xmm39, 16(%r11)

    # comp 3
    movsd %xmm12, %xmm39
    subsd %xmm31, %xmm39
    mulsd %xmm38, %xmm39
    addsd %xmm36, %xmm39
    movsd %xmm39, 24(%r11)

    # comp 4
    movsd %xmm13, %xmm39
    subsd %xmm32, %xmm39
    mulsd %xmm38, %xmm39
    addsd %xmm37, %xmm39
    movsd %xmm39, 32(%r11)
    jmp .Lnext_face

.Lhllc_Fr_SR:
    # F_R + S_R*(U*_R - U_R)
    movsd -32(%rbp), %xmm4   # q*
    movsd %xmm21, %xmm5
    subsd %xmm11, %xmm5      # N_R
    movsd %xmm21, %xmm6
    subsd %xmm4, %xmm6       # D_R
    movsd %xmm10, %xmm7
    mulsd %xmm5, %xmm7
    divsd %xmm6, %xmm7       # U*_R[0]

    # p* = rho_L*N_L*(q*-u_L) + p_L
    movsd %xmm20, %xmm8
    subsd %xmm1, %xmm8       # N_L
    movsd %xmm0, %xmm9
    mulsd %xmm8, %xmm9
    movsd %xmm4, %xmm10
    subsd %xmm1, %xmm10
    mulsd %xmm9, %xmm10
    addsd 32(%r8), %xmm10    # p*

    # U*_R[1] = U*_R[0]*q*
    movsd %xmm7, %xmm11
    mulsd %xmm4, %xmm11

    # U*_R[2] = rho_R*v_R*N_R/D_R
    movsd %xmm10, %xmm12
    mulsd %xmm5, %xmm12
    divsd %xmm6, %xmm12
    mulsd 16(%r9), %xmm12

    # U*_R[3] = rho_R*w_R*N_R/D_R
    movsd %xmm10, %xmm13
    mulsd %xmm5, %xmm13
    divsd %xmm6, %xmm13
    mulsd 24(%r9), %xmm13

    # U*_R[4] = (E_R*N_R + p*q* - p_R*u_R)/D_R
    movsd -24(%rbp), %xmm14
    mulsd %xmm5, %xmm14
    movsd %xmm4, %xmm15
    mulsd %xmm10, %xmm15
    addsd %xmm15, %xmm14
    movsd 32(%r9), %xmm15
    mulsd %xmm11, %xmm15
    subsd %xmm15, %xmm14
    divsd %xmm6, %xmm14

    # U_R
    movsd %xmm10, %xmm16    # rho_R
    movsd %xmm10, %xmm17
    mulsd %xmm11, %xmm17   # rho_R*u_R
    movsd %xmm10, %xmm18
    mulsd 16(%r9), %xmm18
    movsd %xmm10, %xmm19
    mulsd 24(%r9), %xmm19
    movsd -24(%rbp), %xmm20  # E_R

    # F_R
    movsd %xmm10, %xmm21
    mulsd %xmm11, %xmm21      # F1_R
    movsd %xmm10, %xmm22
    mulsd %xmm11, %xmm22
    mulsd %xmm11, %xmm22
    addsd 32(%r9), %xmm22     # F2_R
    movsd %xmm10, %xmm23
    mulsd %xmm11, %xmm23
    mulsd 16(%r9), %xmm23     # F3_R
    movsd %xmm10, %xmm24
    mulsd %xmm11, %xmm24
    mulsd 24(%r9), %xmm24     # F4_R
    movsd -24(%rbp), %xmm25
    addsd 32(%r9), %xmm25
    mulsd %xmm11, %xmm25      # F5_R

    movsd %xmm21, %xmm26
    movsd %xmm7, %xmm26
    subsd %xmm16, %xmm26
    mulsd %xmm21, %xmm26
    addsd %xmm21, %xmm26
    movsd %xmm26, 0(%r11)

    movsd %xmm11, %xmm26
    subsd %xmm17, %xmm26
    mulsd %xmm21, %xmm26
    addsd %xmm22, %xmm26
    movsd %xmm26, 8(%r11)

    movsd %xmm12, %xmm26
    subsd %xmm18, %xmm26
    mulsd %xmm21, %xmm26
    addsd %xmm23, %xmm26
    movsd %xmm26, 16(%r11)

    movsd %xmm13, %xmm26
    subsd %xmm19, %xmm26
    mulsd %xmm21, %xmm26
    addsd %xmm24, %xmm26
    movsd %xmm26, 24(%r11)

    movsd %xmm14, %xmm26
    subsd %xmm20, %xmm26
    mulsd %xmm21, %xmm26
    addsd %xmm25, %xmm26
    movsd %xmm26, 32(%r11)
    jmp .Lnext_face

.Lhllc_Fr:
    # flux = F_R
    movsd %xmm10, %xmm5
    mulsd %xmm11, %xmm5
    movsd %xmm5, 0(%r11)

    movsd %xmm10, %xmm5
    mulsd %xmm11, %xmm5
    mulsd %xmm11, %xmm5
    addsd 32(%r9), %xmm5
    movsd %xmm5, 8(%r11)

    movsd %xmm10, %xmm5
    mulsd %xmm11, %xmm5
    mulsd %xmm12, %xmm5
    movsd %xmm5, 16(%r11)

    movsd %xmm10, %xmm5
    mulsd %xmm11, %xmm5
    mulsd %xmm13, %xmm5
    movsd %xmm5, 24(%r11)

    movsd -24(%rbp), %xmm5
    addsd 32(%r9), %xmm5
    mulsd %xmm11, %xmm5
    movsd %xmm5, 32(%r11)
    jmp .Lnext_face

.Ldo_hlle:
    # HLLE: if S_L > 0 → F_L ; if S_R < 0 → F_R ; else mix
    xorpd %xmm5, %xmm5
    ucomisd %xmm5, %xmm20
    ja .Lhlle_Fl
    ucomisd %xmm5, %xmm21
    jb .Lhlle_Fr

    # mix: (S_R*F_L - S_L*F_R + S_R*S_L*(U_R-U_L)) / (S_R-S_L)
    movsd %xmm21, %xmm0
    movsd %xmm20, %xmm1
    movsd %xmm21, %xmm2
    subsd %xmm20, %xmm2    # denom = S_R-S_L

    # component 0
    movsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3     # S_R*S_L
    movsd %xmm10, %xmm4
    subsd %xmm9, %xmm4    # rho_R - rho_L
    mulsd %xmm3, %xmm4

    movsd %xmm0, %xmm5
    mulsd %xmm9, %xmm5    # S_R * rho_L*u_L
    movsd %xmm1, %xmm6
    movsd %xmm10, %xmm6
    mulsd %xmm11, %xmm6   # rho_R*u_R
    mulsd %xmm1, %xmm6    # S_L * rho_R*u_R
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    divsd %xmm2, %xmm5
    movsd %xmm5, 0(%r11)

    # component 1
    movsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm10, %xmm4
    mulsd %xmm11, %xmm4
    movsd %xmm9, %xmm5
    mulsd %xmm1, %xmm5
    subsd %xmm5, %xmm4    # rho_R*u_R - rho_L*u_L
    mulsd %xmm3, %xmm4

    movsd %xmm9, %xmm5
    mulsd %xmm1, %xmm5    # F_L1
    mulsd %xmm1, %xmm5
    addsd 32(%r8), %xmm5
    movsd %xmm10, %xmm6
    mulsd %xmm11, %xmm6
    mulsd %xmm11, %xmm6
    addsd 32(%r9), %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm5, %xmm7
    movsd %xmm1, %xmm8
    mulsd %xmm6, %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm4, %xmm7
    divsd %xmm2, %xmm7
    movsd %xmm7, 8(%r11)

    # component 2
    movsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm10, %xmm4
    mulsd 16(%r9), %xmm4
    movsd %xmm9, %xmm5
    mulsd %xmm2, %xmm5
    subsd %xmm5, %xmm4
    mulsd %xmm3, %xmm4

    movsd %xmm9, %xmm5
    mulsd %xmm1, %xmm5
    mulsd %xmm2, %xmm5
    movsd %xmm10, %xmm6
    mulsd %xmm11, %xmm6
    mulsd 16(%r9), %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm5, %xmm7
    movsd %xmm1, %xmm8
    mulsd %xmm6, %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm4, %xmm7
    divsd %xmm2, %xmm7
    movsd %xmm7, 16(%r11)

    # component 3
    movsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm10, %xmm4
    mulsd 24(%r9), %xmm4
    movsd %xmm9, %xmm5
    mulsd %xmm3, %xmm5
    subsd %xmm5, %xmm4
    mulsd %xmm3, %xmm4

    movsd %xmm9, %xmm5
    mulsd %xmm1, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm10, %xmm6
    mulsd %xmm11, %xmm6
    mulsd 24(%r9), %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm5, %xmm7
    movsd %xmm1, %xmm8
    mulsd %xmm6, %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm4, %xmm7
    divsd %xmm2, %xmm7
    movsd %xmm7, 24(%r11)

    # component 4
    movsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3
    movsd -24(%rbp), %xmm4
    subsd -16(%rbp), %xmm4
    mulsd %xmm3, %xmm4

    movsd -16(%rbp), %xmm5
    addsd 32(%r8), %xmm5
    mulsd %xmm1, %xmm5
    movsd -24(%rbp), %xmm6
    addsd 32(%r9), %xmm6
    mulsd %xmm11, %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm5, %xmm7
    movsd %xmm1, %xmm8
    mulsd %xmm6, %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm4, %xmm7
    divsd %xmm2, %xmm7
    movsd %xmm7, 32(%r11)
    jmp .Lnext_face

.Lhlle_Fl:
    # flux = F_L
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, 0(%r11)

    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    mulsd %xmm1, %xmm5
    addsd 32(%r8), %xmm5
    movsd %xmm5, 8(%r11)

    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    mulsd %xmm2, %xmm5
    movsd %xmm5, 16(%r11)

    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm5, 24(%r11)

    movsd -16(%rbp), %xmm5
    addsd 32(%r8), %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, 32(%r11)
    jmp .Lnext_face

.Lhlle_Fr:
    # flux = F_R
    movsd %xmm10, %xmm5
    mulsd %xmm11, %xmm5
    movsd %xmm5, 0(%r11)

    movsd %xmm10, %xmm5
    mulsd %xmm11, %xmm5
    mulsd %xmm11, %xmm5
    addsd 32(%r9), %xmm5
    movsd %xmm5, 8(%r11)

    movsd %xmm10, %xmm5
    mulsd %xmm11, %xmm5
    mulsd %xmm12, %xmm5
    movsd %xmm5, 16(%r11)

    movsd %xmm10, %xmm5
    mulsd %xmm11, %xmm5
    mulsd %xmm13, %xmm5
    movsd %xmm5, 24(%r11)

    movsd -24(%rbp), %xmm5
    addsd 32(%r9), %xmm5
    mulsd %xmm11, %xmm5
    movsd %xmm5, 32(%r11)
    jmp .Lnext_face

.Lzero_flux:
    movq $0, 0(%r11)
    movq $0, 8(%r11)
    movq $0, 16(%r11)
    movq $0, 24(%r11)
    movq $0, 32(%r11)

.Lnext_face:
    addq $40, %r11
    incq %r10
    jmp .Lface_loop

.Ldone:
    addq $96, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.Lhalf: .double 0.5
