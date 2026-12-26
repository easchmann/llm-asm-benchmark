.globl ni_faceflux
.text

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $3072, %rsp
    
    mov %rdi, %r12            # n
    mov %rsi, %r13            # q
    mov %rdx, %r14            # shock  
    mov %rcx, %rbx             # hybrid
    movsd %xmm0, -8(%rbp)      # tiny
    movsd %xmm1, -16(%rbp)     # smalldens
    movsd %xmm2, -24(%rbp)     # smallpres
    movsd %xmm3, -32(%rbp)     # cvisc
    mov %r8, %r15              # flux
    
    # Zero out flux array: 5*(n+1) doubles
    mov %r12, %rax
    add $1, %rax
    imul $5, %rax
    xor %rcx, %rcx
    xorpd %xmm0, %xmm0
    
.zero_flux_loop:
    cmp %rcx, %rax
    jle .zero_flux_done
    movsd %xmm0, (%r15, %rcx, 8)
    inc %rcx
    jmp .zero_flux_loop
    
.zero_flux_done:
    # Main loop through faces: f = 0 to n
    xor %r9, %r9              # f = 0
    
.face_loop:
    cmp %r12, %r9
    jg .face_done
    
    # Get cell indices in q array
    # Cell f-1: index = (f-1+3)*7 = (f+2)*7
    mov %r9, %rax
    add $2, %rax
    imul $7, %rax
    
    # Cell f: index = (f+3)*7
    mov %r9, %rbx
    add $3, %rbx
    imul $7, %rbx
    
    # Load left state (right side of cell f-1)
    movsd (%r13, %rax, 8), %xmm4      # rho_L
    movsd 8(%r13, %rax, 8), %xmm5    # u_L
    movsd 16(%r13, %rax, 8), %xmm6   # v_L
    movsd 24(%r13, %rax, 8), %xmm7   # w_L
    movsd 32(%r13, %rax, 8), %xmm8   # p_L
    movsd 40(%r13, %rax, 8), %xmm2   # gamma_L
    movsd 48(%r13, %rax, 8), %xmm3   # re_L
    
    # Load right state (left side of cell f)
    movsd (%r13, %rbx, 8), %xmm9      # rho_R
    movsd 8(%r13, %rbx, 8), %xmm10   # u_R
    movsd 16(%r13, %rbx, 8), %xmm11  # v_R
    movsd 24(%r13, %rbx, 8), %xmm12  # w_R
    movsd 32(%r13, %rbx, 8), %xmm13  # p_R
    movsd 40(%r13, %rbx, 8), %xmm14  # gamma_R
    movsd 48(%r13, %rbx, 8), %xmm15  # re_R
    
    # Check for tiny values: min(rho_L, rho_R, p_L, p_R) < tiny
    movsd -8(%rbp), %xmm0      # tiny
    movsd %xmm4, %xmm1
    minsd %xmm9, %xmm1
    minsd %xmm8, %xmm1
    minsd %xmm13, %xmm1
    comisd %xmm0, %xmm1
    jb .tiny_flux              # if min < tiny, use zero flux
    
    # Compute sound speeds: c = sqrt(gamma*p/rho)
    movsd %xmm2, %xmm0        # gamma_L
    mulsd %xmm8, %xmm0        # gamma_L * p_L
    divsd %xmm4, %xmm0        # / rho_L
    sqrtsd %xmm0, %xmm0       # c_L
    
    movsd %xmm14, %xmm1       # gamma_R
    mulsd %xmm13, %xmm1       # gamma_R * p_R
    divsd %xmm9, %xmm1        # / rho_R
    sqrtsd %xmm1, %xmm1       # c_R
    
    # Compute wave speeds
    movsd %xmm5, %xmm16       # u_L
    subsd %xmm0, %xmm16       # u_L - c_L
    movsd %xmm10, %xmm17      # u_R
    subsd %xmm1, %xmm17       # u_R - c_R
    minsd %xmm17, %xmm16      # SL = min(u_L - c_L, u_R - c_R)
    
    movsd %xmm5, %xmm17       # u_L
    addsd %xmm0, %xmm17       # u_L + c_L
    movsd %xmm10, %xmm18      # u_R
    addsd %xmm1, %xmm18       # u_R + c_R
    maxsd %xmm18, %xmm17      # SR = max(u_L + c_L, u_R + c_R)
    
    # Conservative variables
    # U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L)
    movsd %xmm4, %xmm19       # rho_L
    movsd %xmm4, %xmm20
    mulsd %xmm5, %xmm20       # rho_L*u_L
    movsd %xmm4, %xmm21
    mulsd %xmm6, %xmm21       # rho_L*v_L
    movsd %xmm4, %xmm22
    mulsd %xmm7, %xmm22       # rho_L*w_L
    
    movsd %xmm5, %xmm23       # u_L
    mulsd %xmm23, %xmm23      # u_L^2
    movsd %xmm6, %xmm24
    mulsd %xmm24, %xmm24      # v_L^2
    addsd %xmm24, %xmm23
    movsd %xmm7, %xmm24
    mulsd %xmm24, %xmm24      # w_L^2
    addsd %xmm24, %xmm23      # u_L^2 + v_L^2 + w_L^2
    mulsd %xmm4, %xmm23
    mulsd .LC_half(%rip), %xmm23   # 0.5*rho_L*||u_L||^2
    addsd %xmm3, %xmm23       # + re_L = E_L
    
    # U_R = (rho_R, rho_R*u_R, rho_R*v_R, rho_R*w_R, E_R)
    movsd %xmm9, %xmm25       # rho_R
    movsd %xmm9, %xmm26
    mulsd %xmm10, %xmm26      # rho_R*u_R
    movsd %xmm9, %xmm27
    mulsd %xmm11, %xmm27      # rho_R*v_R
    movsd %xmm9, %xmm28
    mulsd %xmm12, %xmm28      # rho_R*w_R
    
    movsd %xmm10, %xmm29      # u_R
    mulsd %xmm29, %xmm29      # u_R^2
    movsd %xmm11, %xmm30
    mulsd %xmm30, %xmm30      # v_R^2
    addsd %xmm30, %xmm29
    movsd %xmm12, %xmm30
    mulsd %xmm30, %xmm30      # w_R^2
    addsd %xmm30, %xmm29      # u_R^2 + v_R^2 + w_R^2
    mulsd %xmm9, %xmm29
    mulsd .LC_half(%rip), %xmm29   # 0.5*rho_R*||u_R||^2
    addsd %xmm15, %xmm29      # + re_R = E_R
    
    # Compute F_L and F_R
    # F_k[0] = U_k[0] * u_k = rho*u
    movsd %xmm20, %xmm30      # rho_L*u_L
    mulsd %xmm5, %xmm30       # F_L[0]
    
    # F_k[1] = U_k[1]*u_k + p = rho*u*u + p
    movsd %xmm20, %xmm31
    mulsd %xmm5, %xmm31
    addsd %xmm8, %xmm31       # F_L[1]
    
    # F_k[2] = U_k[2]*u_k = rho*v*u
    movsd %xmm21, %xmm2
    mulsd %xmm5, %xmm2        # F_L[2]
    
    # F_k[3] = U_k[3]*u_k = rho*w*u
    movsd %xmm22, %xmm3
    mulsd %xmm5, %xmm3        # F_L[3]
    
    # F_k[4] = (E_k + p_k)*u_k
    movsd %xmm23, %xmm24
    addsd %xmm8, %xmm24
    mulsd %xmm5, %xmm24       # F_L[4]
    
    # Similar for R
    movsd %xmm26, %xmm32      # rho_R*u_R
    mulsd %xmm10, %xmm32      # F_R[0]
    
    movsd %xmm26, %xmm33
    mulsd %xmm10, %xmm33
    addsd %xmm13, %xmm33      # F_R[1]
    
    movsd %xmm27, %xmm34
    mulsd %xmm10, %xmm34      # F_R[2]
    
    movsd %xmm28, %xmm35
    mulsd %xmm10, %xmm35      # F_R[3]
    
    movsd %xmm29, %xmm36
    addsd %xmm13, %xmm36
    mulsd %xmm10, %xmm36      # F_R[4]
    
    # Determine which flux to use based on wave speeds
    # SL stored in %xmm16, SR in %xmm17
    xorpd %xmm37, %xmm37      # zero
    
    ucomisd %xmm37, %xmm16    # SL vs 0
    jae .use_F_L               # if SL >= 0, use F_L
    
    ucomisd %xmm17, %xmm37    # SR vs 0
    jbe .use_F_R               # if SR < 0, use F_R
    
    # Two-rarefaction Riemann solver (intermediate case)
    # rho_L * (SL - u_L)
    movsd %xmm4, %xmm38
    movsd %xmm16, %xmm39
    subsd %xmm5, %xmm39
    mulsd %xmm38, %xmm39      # lm
    
    # rho_R * (SR - u_R)
    movsd %xmm9, %xmm40
    movsd %xmm17, %xmm41
    subsd %xmm10, %xmm41
    mulsd %xmm40, %xmm41      # rm
    
    # qs = (rm*u_R - lm*u_L + p_L - p_R) / (rm - lm)
    movsd %xmm41, %xmm42
    mulsd %xmm10, %xmm42
    movsd %xmm39, %xmm43
    mulsd %xmm5, %xmm43
    subsd %xmm43, %xmm42
    addsd %xmm8, %xmm42
    subsd %xmm13, %xmm42      # numerator
    
    movsd %xmm41, %xmm43
    subsd %xmm39, %xmm43      # rm - lm
    divsd %xmm43, %xmm42      # qs
    
    # ps = lm * (qs - u_L) + p_L
    movsd %xmm39, %xmm43
    movsd %xmm42, %xmm44
    subsd %xmm5, %xmm44
    mulsd %xmm43, %xmm44
    addsd %xmm8, %xmm44       # ps
    
    # Choose K based on qs sign
    xorpd %xmm45, %xmm45
    ucomisd %xmm42, %xmm45    # qs vs 0
    jae .qs_positive           # if qs >= 0
    
    # qs < 0: use R
    movsd %xmm10, %xmm46      # S = SR
    jmp .compute_Us
    
.qs_positive:
    movsd %xmm16, %xmm46      # S = SL
    
.compute_Us:
    # nk = S - u_K
    movsd %xmm46, %xmm47
    ucomisd %xmm42, %xmm45
    jae .use_L_state
    
    subsd %xmm10, %xmm47      # S - u_R
    jmp .have_nk
    
.use_L_state:
    subsd %xmm5, %xmm47       # S - u_L
    
.have_nk:
    # dk = S - qs
    movsd %xmm46, %xmm48
    subsd %xmm42, %xmm48      # dk
    
    # Us[0] = rho_K * nk / dk
    ucomisd %xmm45, %xmm42
    jae .rho_from_L
    
    movsd %xmm9, %xmm49       # rho_R
    jmp .have_rho_K
    
.rho_from_L:
    movsd %xmm4, %xmm49       # rho_L
    
.have_rho_K:
    movsd %xmm49, %xmm50
    mulsd %xmm47, %xmm50
    divsd %xmm48, %xmm50      # Us[0]
    
    # Us[1] = Us[0] * qs
    movsd %xmm50, %xmm51
    mulsd %xmm42, %xmm51      # Us[1]
    
    # Us[2] = U_K[2] * nk / dk
    ucomisd %xmm45, %xmm42
    jae .v_from_L
    
    movsd %xmm27, %xmm52      # U_R[2] = rho_R*v_R
    jmp .have_v_K
    
.v_from_L:
    movsd %xmm21, %xmm52      # U_L[2]
    
.have_v_K:
    movsd %xmm52, %xmm53
    mulsd %xmm47, %xmm53
    divsd %xmm48, %xmm53      # Us[2]
    
    # Us[3] = U_K[3] * nk / dk
    ucomisd %xmm45, %xmm42
    jae .w_from_L
    
    movsd %xmm28, %xmm54      # U_R[3] = rho_R*w_R
    jmp .have_w_K
    
.w_from_L:
    movsd %xmm22, %xmm54      # U_L[3]
    
.have_w_K:
    movsd %xmm54, %xmm55
    mulsd %xmm47, %xmm55
    divsd %xmm48, %xmm55      # Us[3]
    
    # Us[4] = (U_K[4]*nk + ps*qs - p_K*u_K) / dk
    ucomisd %xmm45, %xmm42
    jae .e_from_L
    
    movsd %xmm29, %xmm56      # U_R[4]
    movsd %xmm13, %xmm57      # p_R
    movsd %xmm10, %xmm58      # u_R
    jmp .have_e_K
    
.e_from_L:
    movsd %xmm23, %xmm56      # U_L[4]
    movsd %xmm8, %xmm57       # p_L
    movsd %xmm5, %xmm58       # u_L
    
.have_e_K:
    movsd %xmm56, %xmm59
    mulsd %xmm47, %xmm59
    movsd %xmm44, %xmm60
    mulsd %xmm42, %xmm60
    addsd %xmm60, %xmm59
    movsd %xmm57, %xmm60
    mulsd %xmm58, %xmm60
    subsd %xmm60, %xmm59
    divsd %xmm48, %xmm59      # Us[4]
    
    # F = F_K + S*(Us - U_K)
    ucomisd %xmm45, %xmm42
    jae .add_L_flux
    
    # Add R flux
    movsd %xmm32, %xmm30      # F_R[0]
    movsd %xmm50, %xmm60
    subsd %xmm25, %xmm60
    mulsd %xmm46, %xmm60
    addsd %xmm60, %xmm30
    
    movsd %xmm33, %xmm31      # F_R[1]
    movsd %xmm51, %xmm60
    subsd %xmm26, %xmm60
    mulsd %xmm46, %xmm60
    addsd %xmm60, %xmm31
    
    movsd %xmm34, %xmm2       # F_R[2]
    movsd %xmm53, %xmm60
    subsd %xmm27, %xmm60
    mulsd %xmm46, %xmm60
    addsd %xmm60, %xmm2
    
    movsd %xmm35, %xmm3       # F_R[3]
    movsd %xmm55, %xmm60
    subsd %xmm28, %xmm60
    mulsd %xmm46, %xmm60
    addsd %xmm60, %xmm3
    
    movsd %xmm36, %xmm24      # F_R[4]
    movsd %xmm59, %xmm60
    subsd %xmm29, %xmm60
    mulsd %xmm46, %xmm60
    addsd %xmm60, %xmm24
    
    jmp .store_flux
    
.add_L_flux:
    movsd %xmm30, %xmm60      # F_L[0]
    movsd %xmm50, %xmm61
    subsd %xmm19, %xmm61
    mulsd %xmm46, %xmm61
    addsd %xmm61, %xmm60
    movsd %xmm60, %xmm30
    
    movsd %xmm31, %xmm60      # F_L[1]
    movsd %xmm51, %xmm61
    subsd %xmm20, %xmm61
    mulsd %xmm46, %xmm61
    addsd %xmm61, %xmm60
    movsd %xmm60, %xmm31
    
    movsd %xmm2, %xmm60       # F_L[2]
    movsd %xmm53, %xmm61
    subsd %xmm21, %xmm61
    mulsd %xmm46, %xmm61
    addsd %xmm61, %xmm60
    movsd %xmm60, %xmm2
    
    movsd %xmm3, %xmm60       # F_L[3]
    movsd %xmm55, %xmm61
    subsd %xmm22, %xmm61
    mulsd %xmm46, %xmm61
    addsd %xmm61, %xmm60
    movsd %xmm60, %xmm3
    
    movsd %xmm24, %xmm60      # F_L[4]
    movsd %xmm59, %xmm61
    subsd %xmm23, %xmm61
    mulsd %xmm46, %xmm61
    addsd %xmm61, %xmm60
    movsd %xmm60, %xmm24
    
    jmp .store_flux
    
.use_F_L:
    # Use F_L
    jmp .store_flux
    
.use_F_R:
    movsd %xmm32, %xmm30      # F_R[0]
    movsd %xmm33, %xmm31      # F_R[1]
    movsd %xmm34, %xmm2       # F_R[2]
    movsd %xmm35, %xmm3       # F_R[3]
    movsd %xmm36, %xmm24      # F_R[4]
    
.store_flux:
    # Add artificial viscosity if cvisc != 0
    movsd -32(%rbp), %xmm60   # cvisc
    xorpd %xmm61, %xmm61
    ucomisd %xmm61, %xmm60
    je .no_visc
    
    # nu = cvisc * max(u_A - u_B, 0)
    movsd %xmm5, %xmm61       # u_A (=u_L)
    subsd %xmm10, %xmm61      # u_A - u_B
    maxsd %xmm61, %xmm37      # max(..., 0)
    mulsd %xmm60, %xmm61      # nu
    
    # Add nu*(C_A - C_B) to flux
    # C_A[0] = rho_A
    movsd %xmm4, %xmm62
    subsd %xmm9, %xmm62
    mulsd %xmm61, %xmm62
    addsd %xmm62, %xmm30
    
    # C_A[1] = rho_A*u_A
    movsd %xmm20, %xmm62
    subsd %xmm26, %xmm62
    mulsd %xmm61, %xmm62
    addsd %xmm62, %xmm31
    
    # C_A[2] = rho_A*v_A
    movsd %xmm21, %xmm62
    subsd %xmm27, %xmm62
    mulsd %xmm61, %xmm62
    addsd %xmm62, %xmm2
    
    # C_A[3] = rho_A*w_A
    movsd %xmm22, %xmm62
    subsd %xmm28, %xmm62
    mulsd %xmm61, %xmm62
    addsd %xmm62, %xmm3
    
    # C_A[4] = E_A
    movsd %xmm23, %xmm62
    subsd %xmm29, %xmm62
    mulsd %xmm61, %xmm62
    addsd %xmm62, %xmm24
    
.no_visc:
    # Store flux components at face f
    mov %r9, %rax
    imul $5, %rax
    movsd %xmm30, (%r15, %rax, 8)
    movsd %xmm31, 8(%r15, %rax, 8)
    movsd %xmm2, 16(%r15, %rax, 8)
    movsd %xmm3, 24(%r15, %rax, 8)
    movsd %xmm24, 32(%r15, %rax, 8)
    
    inc %r9
    jmp .face_loop
    
.tiny_flux:
    # Store zero flux
    mov %r9, %rax
    imul $5, %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r15, %rax, 8)
    movsd %xmm0, 8(%r15, %rax, 8)
    movsd %xmm0, 16(%r15, %rax, 8)
    movsd %xmm0, 24(%r15, %rax, 8)
    movsd %xmm0, 32(%r15, %rax, 8)
    inc %r9
    jmp .face_loop
    
.face_done:
    add $3072, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.LC_half:
    .double 0.5
