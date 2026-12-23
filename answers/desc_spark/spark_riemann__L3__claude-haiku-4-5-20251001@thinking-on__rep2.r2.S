.text
.globl spark_riemann

spark_riemann:
    # Arguments (System V AMD64 ABI):
    # rdi = n
    # rsi = qm
    # rdx = qp
    # rcx = shock
    # r8 = hybrid
    # xmm0 = tiny
    # r9 = flux
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    subq $400, %rsp
    
    # Stack layout:
    # [rsp+0]: tiny
    # [rsp+8]: c_L
    # [rsp+16]: c_R
    # [rsp+24]: E_L
    # [rsp+32]: E_R
    # [rsp+40]: SL
    # [rsp+48]: SR
    # [rsp+56]: qs
    # [rsp+64]: ps
    # [rsp+72-112]: flux components (5 doubles)
    # [rsp+120+]: temporaries
    
    movsd %xmm0, (%rsp)  # Save tiny
    
    testq %rdi, %rdi
    jle .done
    
    xorl %r10d, %r10d  # f = 0
    
.loop_face:
    cmpl %edi, %r10d
    jge .done
    
    # Calculate base offsets: 7 * 8 = 56 bytes per cell
    movq %r10, %r11
    imulq $56, %r11
    
    movq %r11, %r12
    addq $56, %r12  # qm offset for cell f
    
    # Load left state from qp[7*f + v] for cell f-1
    movsd (%rdx, %r11), %xmm1      # rho_L
    movsd 8(%rdx, %r11), %xmm2    # u_L
    movsd 16(%rdx, %r11), %xmm3   # v_L
    movsd 24(%rdx, %r11), %xmm4   # w_L
    movsd 32(%rdx, %r11), %xmm5   # p_L
    movsd 40(%rdx, %r11), %xmm6   # gamma_L
    movsd 48(%rdx, %r11), %xmm7   # E_vol_L
    
    # Load right state from qm[7*(f+1) + v] for cell f
    movsd (%rsi, %r12), %xmm8     # rho_R
    movsd 8(%rsi, %r12), %xmm9    # u_R
    movsd 16(%rsi, %r12), %xmm10  # v_R
    movsd 24(%rsi, %r12), %xmm11  # w_R
    movsd 32(%rsi, %r12), %xmm12  # p_R
    movsd 40(%rsi, %r12), %xmm13  # gamma_R
    movsd 48(%rsi, %r12), %xmm14  # E_vol_R
    
    # Check tiny condition: if 0 < rho or p < tiny, zero flux
    pxor %xmm0, %xmm0
    movsd (%rsp), %xmm15  # tiny
    
    xorl %ebx, %ebx  # zero_flag
    
    # Check rho_L: if 0 < rho_L < tiny, set flag
    ucomisd %xmm0, %xmm1
    jbe .check_rho_r
    ucomisd %xmm1, %xmm15
    jb .set_zero
.check_rho_r:
    ucomisd %xmm0, %xmm8
    jbe .check_p_l
    ucomisd %xmm8, %xmm15
    jb .set_zero
.check_p_l:
    ucomisd %xmm0, %xmm5
    jbe .check_p_r
    ucomisd %xmm5, %xmm15
    jb .set_zero
.check_p_r:
    ucomisd %xmm0, %xmm12
    jbe .compute_flux
    ucomisd %xmm12, %xmm15
    jb .set_zero
    jmp .compute_flux
    
.set_zero:
    movl $1, %ebx
    
.compute_flux:
    testl %ebx, %ebx
    jnz .output_zero
    
    # Compute sound speeds: c = sqrt(gamma * p / rho)
    movsd %xmm6, %xmm0
    mulsd %xmm5, %xmm0
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 8(%rsp)  # c_L
    
    movsd %xmm13, %xmm0
    mulsd %xmm12, %xmm0
    divsd %xmm8, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 16(%rsp)  # c_R
    
    # Compute E_L = 0.5 * rho_L * (u^2 + v^2 + w^2) + E_vol_L
    movsd %xmm2, %xmm0
    mulsd %xmm2, %xmm0  # u^2
    movsd %xmm3, %xmm14
    mulsd %xmm3, %xmm14
    addsd %xmm14, %xmm0  # u^2 + v^2
    movsd %xmm4, %xmm14
    mulsd %xmm4, %xmm14
    addsd %xmm14, %xmm0  # u^2 + v^2 + w^2
    movsd .const_0p5(%rip), %xmm14
    mulsd %xmm14, %xmm0
    mulsd %xmm1, %xmm0
    addsd %xmm7, %xmm0
    movsd %xmm0, 24(%rsp)  # E_L
    
    # Compute E_R
    movsd %xmm9, %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm10, %xmm14
    mulsd %xmm10, %xmm14
    addsd %xmm14, %xmm0
    movsd %xmm11, %xmm14
    mulsd %xmm11, %xmm14
    addsd %xmm14, %xmm0
    movsd .const_0p5(%rip), %xmm14
    mulsd %xmm14, %xmm0
    mulsd %xmm8, %xmm0
    addsd %xmm7, %xmm0
    movsd %xmm0, 32(%rsp)  # E_R
    
    # Compute wave speeds: SL = min(u_L - c_L, u_R - c_R)
    movsd 8(%rsp), %xmm0  # c_L
    movsd %xmm2, %xmm14
    subsd %xmm0, %xmm14  # u_L - c_L
    
    movsd 16(%rsp), %xmm0  # c_R
    movsd %xmm9, %xmm13
    subsd %xmm0, %xmm13  # u_R - c_R
    
    minsd %xmm13, %xmm14
    movsd %xmm14, 40(%rsp)  # SL
    
    # Compute SR = max(u_L + c_L, u_R + c_R)
    movsd 8(%rsp), %xmm0
    movsd %xmm2, %xmm14
    addsd %xmm0, %xmm14  # u_L + c_L
    
    movsd 16(%rsp), %xmm0
    movsd %xmm9, %xmm13
    addsd %xmm0, %xmm13  # u_R + c_R
    
    maxsd %xmm14, %xmm13
    movsd %xmm13, 48(%rsp)  # SR
    
    # Determine HLLE vs HLLC
    testq %r8, %r8
    jz .use_hllc
    
    # Check shock flags: shock[f] for cell f-1, shock[f+1] for cell f
    movq %r10, %r13
    addq $1, %r13
    movq (%rcx, %r13, 8), %rax
    testq %rax, %rax
    jnz .use_hlle_solver
    
    movq %r10, %r13
    addq $2, %r13
    movq (%rcx, %r13, 8), %rax
    testq %rax, %rax
    jz .use_hllc
    
.use_hlle_solver:
    movsd 40(%rsp), %xmm0  # SL
    pxor %xmm13, %xmm13
    ucomisd %xmm13, %xmm0
    jg .flux_left_hlle
    
    movsd 48(%rsp), %xmm0  # SR
    ucomisd %xmm0, %xmm13
    jl .flux_right_hlle
    
    # HLLE intermediate flux
    # (SR*FL - SL*FR + SR*SL*(UR - UL)) / (SR - SL)
    
    # Compute FL = (rho*u, rho*u*u+p, rho*u*v, rho*u*w, (E+p)*u)
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 72(%rsp)  # FL[0]
    
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mulsd %xmm2, %xmm0
    addsd %xmm5, %xmm0
    movsd %xmm0, 80(%rsp)  # FL[1]
    
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mulsd %xmm3, %xmm0
    movsd %xmm0, 88(%rsp)  # FL[2]
    
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mulsd %xmm4, %xmm0
    movsd %xmm0, 96(%rsp)  # FL[3]
    
    movsd 24(%rsp), %xmm0
    addsd %xmm5, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 104(%rsp)  # FL[4]
    
    # Compute FR
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, 120(%rsp)  # FR[0]
    
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    mulsd %xmm9, %xmm0
    addsd %xmm12, %xmm0
    movsd %xmm0, 128(%rsp)  # FR[1]
    
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    mulsd %xmm10, %xmm0
    movsd %xmm0, 136(%rsp)  # FR[2]
    
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    mulsd %xmm11, %xmm0
    movsd %xmm0, 144(%rsp)  # FR[3]
    
    movsd 32(%rsp), %xmm0
    addsd %xmm12, %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, 152(%rsp)  # FR[4]
    
    movsd 40(%rsp), %xmm13  # SL
    movsd 48(%rsp), %xmm14  # SR
    movsd %xmm14, %xmm0
    subsd %xmm13, %xmm0  # SR - SL
    
    # For each component of flux
    movsd 72(%rsp), %xmm15
    mulsd %xmm14, %xmm15  # SR * FL[0]
    movsd 120(%rsp), %xmm11
    mulsd %xmm13, %xmm11  # SL * FR[0]
    subsd %xmm11, %xmm15  # SR*FL - SL*FR
    
    # Add SR*SL*(UR[0] - UL[0])
    movsd %xmm13, %xmm11
    mulsd %xmm14, %xmm11  # SL*SR
    movsd %xmm8, %xmm12
    subsd %xmm1, %xmm12  # rho_R - rho_L
    mulsd %xmm11, %xmm12
    addsd %xmm12, %xmm15
    divsd %xmm0, %xmm15
    movsd %xmm15, 72(%rsp)  # flux[0]
    
    # Similar for other components
    movsd 80(%rsp), %xmm15
    mulsd %xmm14, %xmm15
    movsd 128(%rsp), %xmm11
    mulsd %xmm13, %xmm11
    subsd %xmm11, %xmm15
    
    movsd %xmm13, %xmm11
    mulsd %xmm14, %xmm11
    movsd %xmm8, %xmm12
    mulsd %xmm9, %xmm12
    movsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    subsd %xmm6, %xmm12
    mulsd %xmm11, %xmm12
    addsd %xmm12, %xmm15
    divsd %xmm0, %xmm15
    movsd %xmm15, 80(%rsp)
    
    movsd 88(%rsp), %xmm15
    mulsd %xmm14, %xmm15
    movsd 136(%rsp), %xmm11
    mulsd %xmm13, %xmm11
    subsd %xmm11, %xmm15
    
    movsd %xmm13, %xmm11
    mulsd %xmm14, %xmm11
    movsd %xmm8, %xmm12
    mulsd %xmm10, %xmm12
    movsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    subsd %xmm6, %xmm12
    mulsd %xmm11, %xmm12
    addsd %xmm12, %xmm15
    divsd %xmm0, %xmm15
    movsd %xmm15, 88(%rsp)
    
    movsd 96(%rsp), %xmm15
    mulsd %xmm14, %xmm15
    movsd 144(%rsp), %xmm11
    mulsd %xmm13, %xmm11
    subsd %xmm11, %xmm15
    
    movsd %xmm13, %xmm11
    mulsd %xmm14, %xmm11
    movsd %xmm8, %xmm12
    mulsd %xmm11, %xmm12
    movsd %xmm1, %xmm6
    mulsd %xmm4, %xmm6
    subsd %xmm6, %xmm12
    mulsd %xmm11, %xmm12
    addsd %xmm12, %xmm15
    divsd %xmm0, %xmm15
    movsd %xmm15, 96(%rsp)
    
    movsd 104(%rsp), %xmm15
    mulsd %xmm14, %xmm15
    movsd 152(%rsp), %xmm11
    mulsd %xmm13, %xmm11
    subsd %xmm11, %xmm15
    
    movsd %xmm13, %xmm11
    mulsd %xmm14, %xmm11
    movsd 32(%rsp), %xmm12
    movsd 24(%rsp), %xmm6
    subsd %xmm6, %xmm12
    mulsd %xmm11, %xmm12
    addsd %xmm12, %xmm15
    divsd %xmm0, %xmm15
    movsd %xmm15, 104(%rsp)
    
    jmp .store_flux
    
.flux_left_hlle:
    # Use left physical flux
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 72(%rsp)
    
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mulsd %xmm2, %xmm0
    addsd %xmm5, %xmm0
    movsd %xmm0, 80(%rsp)
    
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mulsd %xmm3, %xmm0
    movsd %xmm0, 88(%rsp)
    
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mulsd %xmm4, %xmm0
    movsd %xmm0, 96(%rsp)
    
    movsd 24(%rsp), %xmm0
    addsd %xmm5, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 104(%rsp)
    
    jmp .store_flux
    
.flux_right_hlle:
    # Use right physical flux
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, 72(%rsp)
    
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    mulsd %xmm9, %xmm0
    addsd %xmm12, %xmm0
    movsd %xmm0, 80(%rsp)
    
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    mulsd %xmm10, %xmm0
    movsd %xmm0, 88(%rsp)
    
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    mulsd %xmm11, %xmm0
    movsd %xmm0, 96(%rsp)
    
    movsd 32(%rsp), %xmm0
    addsd %xmm12, %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, 104(%rsp)
    
    jmp .store_flux
    
.use_hllc:
    movsd 40(%rsp), %xmm0  # SL
    pxor %xmm13, %xmm13
    ucomisd %xmm13, %xmm0
    jge .hllc_use_left
    
    # Compute qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) / (rhoR*(SR-uR) - rhoL*(SL-uL))
    
    # SR - uR
    movsd 48(%rsp), %xmm0  # SR
    subsd %xmm9, %xmm0    # SR - uR
    movsd %xmm8, %xmm11   # rho_R
    mulsd %xmm9, %xmm11   # rho_R * u_R
    mulsd %xmm0, %xmm11   # rho_R * u_R * (SR - uR)
    
    # SL - u_L
    movsd 40(%rsp), %xmm0  # SL
    subsd %xmm2, %xmm0    # SL - u_L
    movsd %xmm1, %xmm6    # rho_L
    mulsd %xmm2, %xmm6    # rho_L * u_L
    mulsd %xmm0, %xmm6    # rho_L * u_L * (SL - u_L)
    subsd %xmm6, %xmm11   # numerator part 1
    
    addsd %xmm5, %xmm11   # add p_L
    subsd %xmm12, %xmm11  # subtract p_R
    
    # Compute denominator
    movsd 48(%rsp), %xmm0  # SR
    subsd %xmm9, %xmm0    # SR - uR
    movsd %xmm8, %xmm6    # rho_R
    mulsd %xmm0, %xmm6    # rho_R * (SR - uR)
    
    movsd 40(%rsp), %xmm0  # SL
    subsd %xmm2, %xmm0    # SL - u_L
    movsd %xmm1, %xmm15   # rho_L
    mulsd %xmm0, %xmm15   # rho_L * (SL - u_L)
    
    subsd %xmm15, %xmm6
    divsd %xmm6, %xmm11
    movsd %xmm11, 56(%rsp)  # qs
    
    # Compute ps = rho_L * (SL - u_L) * (qs - u_L) + p_L
    movsd 40(%rsp), %xmm0  # SL
    subsd %xmm2, %xmm0    # SL - u_L
    movsd %xmm1, %xmm6    # rho_L
    mulsd %xmm0, %xmm6    # rho_L * (SL - u_L)
    
    movsd 56(%rsp), %xmm0  # qs
    subsd %xmm2, %xmm0    # qs - u_L
    mulsd %xmm6, %xmm0    # (qs - u_L) * rho_L * (SL - u_L)
    addsd %xmm5, %xmm0    # add p_L
    movsd %xmm0, 64(%rsp)  # ps
    
    movsd 56(%rsp), %xmm0  # qs
    pxor %xmm13, %xmm13
    ucomisd %xmm13, %xmm0
    jge .hllc_use_left_star
    
    movsd 48(%rsp), %xmm0  # SR
    ucomisd %xmm0, %xmm13
    jl .hllc_use_right
    
.hllc_use_right_star:
    # Use right star state
    movsd 48(%rsp), %xmm0  # SR
    subsd %xmm9, %xmm0    # SR - u_R
    movsd 48(%rsp), %xmm6
    movsd 56(%rsp), %xmm11
    subsd %xmm11, %xmm6   # SR - qs
    divsd %xmm6, %xmm0    # r
    
    movsd %xmm8, %xmm6
    mulsd %xmm0, %xmm6
    movsd %xmm6, 72(%rsp)
    
    movsd %xmm8, %xmm6
    mulsd %xmm0, %xmm6
    mulsd 56(%rsp), %xmm6
    movsd %xmm6, 80(%rsp)
    
    movsd %xmm8, %xmm6
    mulsd %xmm10, %xmm6
    mulsd %xmm0, %xmm6
    movsd %xmm6, 88(%rsp)
    
    movsd %xmm8, %xmm6
    mulsd %xmm11, %xmm6
    mulsd %xmm0, %xmm6
    movsd %xmm6, 96(%rsp)
    
    movsd 32(%rsp), %xmm6
    mulsd %xmm0, %xmm6
    movsd 64(%rsp), %xmm13
    movsd 56(%rsp), %xmm14
    mulsd %xmm14, %xmm13
    movsd %xmm12, %xmm14
    mulsd %xmm9, %xmm14
    subsd %xmm14, %xmm13
    movsd 48(%rsp), %xmm14
    movsd 56(%rsp), %xmm15
    subsd %xmm15, %xmm14
    divsd %xmm14, %xmm13
    addsd %xmm13, %xmm6
    movsd %xmm6, 104(%rsp)
    
    # Add SR * (U* - U_R)
    movsd %xmm8, %xmm6
    mulsd %xmm9, %xmm6
    movsd 72(%rsp), %xmm13
    subsd %xmm8, %xmm13
    movsd 48(%rsp), %xmm14
    mulsd %xmm14, %xmm13
    addsd %xmm13, %xmm6
    movsd %xmm6, 72(%rsp)
    
    movsd %xmm8, %xmm6
    mulsd %xmm9, %xmm6
    mulsd %xmm9, %xmm6
    addsd %xmm12, %xmm6
    movsd 80(%rsp), %xmm13
    subsd %xmm8, %xmm13
    subsd %xmm9, %xmm13
    movsd 48(%rsp), %xmm14
    mulsd %xmm14, %xmm13
    addsd %xmm13, %xmm6
    movsd %xmm6, 80(%rsp)
    
    movsd %xmm8, %xmm6
    mulsd %xmm9, %xmm6
    mulsd %xmm10, %xmm6
    movsd 88(%rsp), %xmm13
    subsd %xmm8, %xmm13
    subsd %xmm10, %xmm13
    movsd 48(%rsp), %xmm14
    mulsd %xmm14, %xmm13
    addsd %xmm13, %xmm6
    movsd %xmm6, 88(%rsp)
    
    movsd %xmm8, %xmm6
    mulsd %xmm9, %xmm6
    mulsd %xmm11, %xmm6
    movsd 96(%rsp), %xmm13
    subsd %xmm8, %xmm13
    subsd %xmm11, %xmm13
    movsd 48(%rsp), %xmm14
    mulsd %xmm14, %xmm13
    addsd %xmm13, %xmm6
    movsd %xmm6, 96(%rsp)
    
    movsd 32(%rsp), %xmm6
    addsd %xmm12, %xmm6
    mulsd %xmm9, %xmm6
    movsd 104(%rsp), %xmm13
    subsd 32(%rsp), %xmm13
    movsd 48(%rsp), %xmm14
    mulsd %xmm14, %xmm13
    addsd %xmm13, %xmm6
    movsd %xmm6, 104(%rsp)
    
    jmp .store_flux
    
.hllc_use_left_star:
    # Use left star state with S = SL
    movsd 40(%rsp), %xmm0  # SL
    subsd %xmm2, %xmm0    # SL - u_L
    movsd 40(%rsp), %xmm6
    movsd 56(%rsp), %xmm11
    subsd %xmm11, %xmm6   # SL - qs
    divsd %xmm6, %xmm0    # r
    
    movsd %xmm1, %xmm6
    mulsd %xmm0, %xmm6
    movsd %xmm6, 72(%rsp)
    
    movsd %xmm1, %xmm6
    mulsd %xmm0, %xmm6
    mulsd 56(%rsp), %xmm6
    movsd %xmm6, 80(%rsp)
    
    movsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    mulsd %xmm0, %xmm6
    movsd %xmm6, 88(%rsp)
    
    movsd %xmm1, %xmm6
    mulsd %xmm4, %xmm6
    mulsd %xmm0, %xmm6
    movsd %xmm6, 96(%rsp)
    
    movsd 24(%rsp), %xmm6
    mulsd %xmm0, %xmm6
    movsd 64(%rsp), %xmm13
    movsd 56(%rsp), %xmm14
    mulsd %xmm14, %xmm13
    movsd %xmm5, %xmm14
    mulsd %xmm2, %xmm14
    subsd %xmm14, %xmm13
    movsd 40(%rsp), %xmm14
    movsd 56(%rsp), %xmm15
    subsd %xmm15, %xmm14
    divsd %xmm14, %xmm13
    addsd %xmm13, %xmm6
    movsd %xmm6, 104(%rsp)
    
    # Add SL * (U* - U_L)
    movsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    movsd 72(%rsp), %xmm13
    subsd %xmm1, %xmm13
    movsd 40(%rsp), %xmm14
    mulsd %xmm14, %xmm13
    addsd %xmm13, %xmm6
    movsd %xmm6, 72(%rsp)
    
    movsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm5, %xmm6
    movsd 80(%rsp), %xmm13
    subsd %xmm1, %xmm13
    subsd %xmm2, %xmm13
    movsd 40(%rsp), %xmm14
    mulsd %xmm14, %xmm13
    addsd %xmm13, %xmm6
    movsd %xmm6, 80(%rsp)
    
    movsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    mulsd %xmm3, %xmm6
    movsd 88(%rsp), %xmm13
    subsd %xmm1, %xmm13
    subsd %xmm3, %xmm13
    movsd 40(%rsp), %xmm14
    mulsd %xmm14, %xmm13
    addsd %xmm13, %xmm6
    movsd %xmm6, 88(%rsp)
    
    movsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    mulsd %xmm4, %xmm6
    movsd 96(%rsp), %xmm13
    subsd %xmm1, %xmm13
    subsd %xmm4, %xmm13
    movsd 40(%rsp), %xmm14
    mulsd %xmm14, %xmm13
    addsd %xmm13, %xmm6
    movsd %xmm6, 96(%rsp)
    
    movsd 24(%rsp), %xmm6
    addsd %xmm5, %xmm6
    mulsd %xmm2, %xmm6
    movsd 104(%rsp), %xmm13
    subsd 24(%rsp), %xmm13
    movsd 40(%rsp), %xmm14
    mulsd %xmm14, %xmm13
    addsd %xmm13, %xmm6
    movsd %xmm6, 104(%rsp)
    
    jmp .store_flux
    
.hllc_use_left:
    # SL >= 0, use left flux
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 72(%rsp)
    
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mulsd %xmm2, %xmm0
    addsd %xmm5, %xmm0
    movsd %xmm0, 80(%rsp)
    
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mulsd %xmm3, %xmm0
    movsd %xmm0, 88(%rsp)
    
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mulsd %xmm4, %xmm0
    movsd %xmm0, 96(%rsp)
    
    movsd 24(%rsp), %xmm0
    addsd %xmm5, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 104(%rsp)
    
    jmp .store_flux
    
.hllc_use_right:
    # SR < 0, use right flux
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, 72(%rsp)
    
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    mulsd %xmm9, %xmm0
    addsd %xmm12, %xmm0
    movsd %xmm0, 80(%rsp)
    
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    mulsd %xmm10, %xmm0
    movsd %xmm0, 88(%rsp)
    
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    mulsd %xmm11, %xmm0
    movsd %xmm0, 96(%rsp)
    
    movsd 32(%rsp), %xmm0
    addsd %xmm12, %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, 104(%rsp)
    
.store_flux:
    # Store 5 flux components at flux[5*f + v]
    movq %r10, %r13
    imulq $40, %r13
    
    movsd 72(%rsp), %xmm0
    movsd %xmm0, (%r9, %r13)
    
    movsd 80(%rsp), %xmm0
    movsd %xmm0, 8(%r9, %r13)
    
    movsd 88(%rsp), %xmm0
    movsd %xmm0, 16(%r9, %r13)
    
    movsd 96(%rsp), %xmm0
    movsd %xmm0, 24(%r9, %r13)
    
    movsd 104(%rsp), %xmm0
    movsd %xmm0, 32(%r9, %r13)
    
    incl %r10d
    jmp .loop_face
    
.output_zero:
    movq %r10, %r13
    imulq $40, %r13
    
    pxor %xmm0, %xmm0
    movsd %xmm0, (%r9, %r13)
    movsd %xmm0, 8(%r9, %r13)
    movsd %xmm0, 16(%r9, %r13)
    movsd %xmm0, 24(%r9, %r13)
    movsd %xmm0, 32(%r9, %r13)
    
    incl %r10d
    jmp .loop_face
    
.done:
    addq $400, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq

.section .rodata
.const_0p5:
    .double 0.5
