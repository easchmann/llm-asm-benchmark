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
    
    subq $256, %rsp
    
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
    
    movsd %xmm0, (%rsp)  # Save tiny
    
    xorl %r10d, %r10d  # f = 0
    
.loop_face:
    cmpl %edi, %r10d
    jge .done
    
    # Calculate offsets for qp and qm
    # qp offset for cell f-1: 7 * (f-1+1) * 8 = 7 * f * 8 = 56*f
    # qm offset for cell f: 7 * (f+1) * 8 = 56*(f+1)
    
    movq %r10, %r11
    imulq $56, %r11  # qp offset
    
    movq %r11, %r12
    addq $56, %r12   # qm offset
    
    # Load left state (from qp, cell f-1)
    movsd (%rdx, %r11), %xmm1      # rho_L
    movsd 8(%rdx, %r11), %xmm2     # u_L
    movsd 16(%rdx, %r11), %xmm3    # v_L
    movsd 24(%rdx, %r11), %xmm4    # w_L
    movsd 32(%rdx, %r11), %xmm5    # p_L
    movsd 40(%rdx, %r11), %xmm6    # gamma_L
    movsd 48(%rdx, %r11), %xmm7    # E_vol_L
    
    # Load right state (from qm, cell f)
    movsd (%rsi, %r12), %xmm8      # rho_R
    movsd 8(%rsi, %r12), %xmm9     # u_R
    movsd 16(%rsi, %r12), %xmm10   # v_R
    movsd 24(%rsi, %r12), %xmm11   # w_R
    movsd 32(%rsi, %r12), %xmm12   # p_R
    movsd 40(%rsi, %r12), %xmm13   # gamma_R
    movsd 48(%rsi, %r12), %xmm14   # E_vol_R
    
    # Check tiny condition
    pxor %xmm0, %xmm0
    movsd (%rsp), %xmm15  # tiny
    
    xorl %ebx, %ebx  # zero_flag = 0
    
    # Check if 0 < rho_L < tiny
    ucomisd %xmm0, %xmm1
    jbe .check_rho_r
    ucomisd %xmm1, %xmm15
    jae .check_rho_r
    movl $1, %ebx
.check_rho_r:
    # Check if 0 < rho_R < tiny
    ucomisd %xmm0, %xmm8
    jbe .check_p_l
    ucomisd %xmm8, %xmm15
    jae .check_p_l
    movl $1, %ebx
.check_p_l:
    # Check if 0 < p_L < tiny
    ucomisd %xmm0, %xmm5
    jbe .check_p_r
    ucomisd %xmm5, %xmm15
    jae .check_p_r
    movl $1, %ebx
.check_p_r:
    # Check if 0 < p_R < tiny
    ucomisd %xmm0, %xmm12
    jbe .compute_flux
    ucomisd %xmm12, %xmm15
    jae .compute_flux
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
    movsd %xmm3, %xmm15
    mulsd %xmm3, %xmm15
    addsd %xmm15, %xmm0  # u^2 + v^2
    movsd %xmm4, %xmm15
    mulsd %xmm4, %xmm15
    addsd %xmm15, %xmm0  # u^2 + v^2 + w^2
    movsd .const_0p5(%rip), %xmm15
    mulsd %xmm15, %xmm0  # 0.5 * (u^2 + v^2 + w^2)
    mulsd %xmm1, %xmm0   # 0.5 * rho * (u^2 + v^2 + w^2)
    addsd %xmm7, %xmm0   # + E_vol
    movsd %xmm0, 24(%rsp)  # E_L
    
    # Compute E_R = 0.5 * rho_R * (u^2 + v^2 + w^2) + E_vol_R
    movsd %xmm9, %xmm0
    mulsd %xmm9, %xmm0  # u^2
    movsd %xmm10, %xmm15
    mulsd %xmm10, %xmm15
    addsd %xmm15, %xmm0  # u^2 + v^2
    movsd %xmm11, %xmm15
    mulsd %xmm11, %xmm15
    addsd %xmm15, %xmm0  # u^2 + v^2 + w^2
    movsd .const_0p5(%rip), %xmm15
    mulsd %xmm15, %xmm0
    mulsd %xmm8, %xmm0
    addsd %xmm14, %xmm0
    movsd %xmm0, 32(%rsp)  # E_R
    
    # Compute SL = min(u_L - c_L, u_R - c_R)
    movsd 8(%rsp), %xmm0   # c_L
    movsd %xmm2, %xmm15
    subsd %xmm0, %xmm15   # u_L - c_L
    
    movsd 16(%rsp), %xmm0  # c_R
    movsd %xmm9, %xmm13
    subsd %xmm0, %xmm13   # u_R - c_R
    
    ucomisd %xmm13, %xmm15
    jbe .sl_is_left
    movsd %xmm13, %xmm15
.sl_is_left:
    movsd %xmm15, 40(%rsp)  # SL
    
    # Compute SR = max(u_L + c_L, u_R + c_R)
    movsd 8(%rsp), %xmm0
    movsd %xmm2, %xmm15
    addsd %xmm0, %xmm15  # u_L + c_L
    
    movsd 16(%rsp), %xmm0
    movsd %xmm9, %xmm13
    addsd %xmm0, %xmm13  # u_R + c_R
    
    ucomisd %xmm15, %xmm13
    jae .sr_is_right
    movsd %xmm15, %xmm13
.sr_is_right:
    movsd %xmm13, 48(%rsp)  # SR
    
    # Determine HLLE vs HLLC
    testq %r8, %r8
    jz .use_hllc
    
    # Check shock flags: shock[f] and shock[f+1]
    movq (%rcx, %r10, 8), %rax      # shock[f] for cell f-1
    testq %rax, %rax
    jnz .use_hlle
    
    movq 8(%rcx, %r10, 8), %rax     # shock[f+1] for cell f
    testq %rax, %rax
    jz .use_hllc
    
.use_hlle:
    # HLLE flux computation
    movsd 40(%rsp), %xmm0  # SL
    pxor %xmm13, %xmm13
    ucomisd %xmm13, %xmm0
    jg .flux_left_hlle
    
    movsd 48(%rsp), %xmm0  # SR
    ucomisd %xmm0, %xmm13
    jl .flux_right_hlle
    
    # HLLE intermediate: (SR*FL - SL*FR + SR*SL*(UR - UL)) / (SR - SL)
    # Compute physical fluxes and conserved states
    
    # Left physical flux
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0  # rho*u
    movsd %xmm0, 80(%rsp)  # temp storage
    
    # Right physical flux
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, 120(%rsp)
    
    # SR - SL
    movsd 48(%rsp), %xmm0
    subsd 40(%rsp), %xmm0
    movsd %xmm0, 88(%rsp)  # temp denom
    
    # Compute each flux component via HLLE formula
    # flux[0] = (SR*FL[0] - SL*FR[0] + SR*SL*(UR[0] - UL[0])) / (SR - SL)
    movsd 48(%rsp), %xmm15
    mulsd 80(%rsp), %xmm15  # SR * FL[0]
    
    movsd 40(%rsp), %xmm13
    mulsd 120(%rsp), %xmm13 # SL * FR[0]
    subsd %xmm13, %xmm15    # SR*FL[0] - SL*FR[0]
    
    movsd 40(%rsp), %xmm13
    mulsd 48(%rsp), %xmm13  # SL * SR
    movsd %xmm8, %xmm14
    subsd %xmm1, %xmm14     # rho_R - rho_L
    mulsd %xmm13, %xmm14    # SL*SR*(rho_R - rho_L)
    addsd %xmm14, %xmm15
    divsd 88(%rsp), %xmm15
    movsd %xmm15, 72(%rsp)
    
    # flux[1]
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mulsd %xmm2, %xmm0
    addsd %xmm5, %xmm0     # rho*u^2 + p (FL[1])
    
    movsd %xmm8, %xmm13
    mulsd %xmm9, %xmm13
    mulsd %xmm9, %xmm13
    addsd %xmm12, %xmm13   # rho*u^2 + p (FR[1])
    
    movsd 48(%rsp), %xmm15
    mulsd %xmm0, %xmm15    # SR * FL[1]
    
    movsd 40(%rsp), %xmm14
    mulsd %xmm13, %xmm14   # SL * FR[1]
    subsd %xmm14, %xmm15
    
    movsd 40(%rsp), %xmm14
    mulsd 48(%rsp), %xmm14
    movsd %xmm8, %xmm13
    mulsd %xmm9, %xmm13
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    subsd %xmm0, %xmm13
    mulsd %xmm14, %xmm13
    addsd %xmm13, %xmm15
    divsd 88(%rsp), %xmm15
    movsd %xmm15, 80(%rsp)
    
    # flux[2]
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mulsd %xmm3, %xmm0
    
    movsd %xmm8, %xmm13
    mulsd %xmm9, %xmm13
    mulsd %xmm10, %xmm13
    
    movsd 48(%rsp), %xmm15
    mulsd %xmm0, %xmm15
    
    movsd 40(%rsp), %xmm14
    mulsd %xmm13, %xmm14
    subsd %xmm14, %xmm15
    
    movsd 40(%rsp), %xmm14
    mulsd 48(%rsp), %xmm14
    movsd %xmm8, %xmm1
    mulsd %xmm10, %xmm1
    subsd %xmm3, %xmm1
    mulsd %xmm14, %xmm1
    addsd %xmm1, %xmm15
    divsd 88(%rsp), %xmm15
    movsd %xmm15, 88(%rsp)
    
    # flux[3]
    movsd (%rdx, %r11), %xmm1
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mulsd %xmm4, %xmm0
    
    movsd (%rsi, %r12), %xmm8
    movsd %xmm8, %xmm13
    mulsd %xmm9, %xmm13
    mulsd %xmm11, %xmm13
    
    movsd 48(%rsp), %xmm15
    mulsd %xmm0, %xmm15
    
    movsd 40(%rsp), %xmm14
    mulsd %xmm13, %xmm14
    subsd %xmm14, %xmm15
    
    movsd 40(%rsp), %xmm14
    mulsd 48(%rsp), %xmm14
    movsd %xmm8, %xmm13
    mulsd %xmm11, %xmm13
    subsd %xmm4, %xmm13
    mulsd %xmm14, %xmm13
    addsd %xmm13, %xmm15
    movsd 88(%rsp), %xmm14
    divsd %xmm14, %xmm15
    movsd %xmm15, 96(%rsp)
    
    # flux[4]
    movsd 24(%rsp), %xmm0
    addsd 32(%rsp), %xmm0
    movsd 32(%rsp), %xmm13
    movsd 24(%rsp), %xmm14
    subsd %xmm14, %xmm13
    
    movsd 48(%rsp), %xmm15
    mulsd %xmm0, %xmm15
    
    movsd 40(%rsp), %xmm14
    movsd 32(%rsp), %xmm0
    addsd 12(%rsi, %r12), %xmm0
    movsd 8(%rsi, %r12), %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm14, %xmm0
    subsd %xmm0, %xmm15
    
    movsd 40(%rsp), %xmm14
    mulsd 48(%rsp), %xmm14
    mulsd %xmm13, %xmm14
    addsd %xmm14, %xmm15
    movsd 88(%rsp), %xmm14
    divsd %xmm14, %xmm15
    movsd %xmm15, 104(%rsp)
    
    jmp .store_flux
    
.flux_left_hlle:
    # Use left physical flux
    movsd (%rdx, %r11), %xmm1
    movsd 8(%rdx, %r11), %xmm2
    movsd 16(%rdx, %r11), %xmm3
    movsd 24(%rdx, %r11), %xmm4
    movsd 32(%rdx, %r11), %xmm5
    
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
    movsd (%rsi, %r12), %xmm8
    movsd 8(%rsi, %r12), %xmm9
    movsd 16(%rsi, %r12), %xmm10
    movsd 24(%rsi, %r12), %xmm11
    movsd 32(%rsi, %r12), %xmm12
    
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
    # HLLC solver
    movsd 40(%rsp), %xmm0  # SL
    pxor %xmm13, %xmm13
    ucomisd %xmm13, %xmm0
    jge .hllc_left_flux
    
    # Compute qs and ps for contact discontinuity
    # qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) / (rhoR*(SR-uR) - rhoL*(SL-uL))
    
    movsd 48(%rsp), %xmm0
    subsd %xmm9, %xmm0
    movsd (%rsi, %r12), %xmm8
    movsd 8(%rsi, %r12), %xmm9
    movsd %xmm8, %xmm15
    mulsd %xmm9, %xmm15
    mulsd %xmm0, %xmm15
    
    movsd 40(%rsp), %xmm0
    subsd (%rdx, %r11, 1), %xmm0
    movsd (%rdx, %r11), %xmm1
    movsd 8(%rdx, %r11), %xmm2
    movsd %xmm1, %xmm13
    mulsd %xmm2, %xmm13
    mulsd %xmm0, %xmm13
    
    subsd %xmm13, %xmm15
    addsd 32(%rdx, %r11), %xmm15
    subsd 32(%rsi, %r12), %xmm15
    
    # Denominator
    movsd 48(%rsp), %xmm0
    subsd %xmm9, %xmm0
    movsd %xmm8, %xmm13
    mulsd %xmm0, %xmm13
    
    movsd 40(%rsp), %xmm0
    subsd %xmm2, %xmm0
    movsd %xmm1, %xmm14
    mulsd %xmm0, %xmm14
    
    subsd %xmm14, %xmm13
    divsd %xmm13, %xmm15
    movsd %xmm15, 56(%rsp)  # qs
    
    # ps = rhoL * (SL - uL) * (qs - uL) + pL
    movsd 40(%rsp), %xmm0
    subsd %xmm2, %xmm0
    movsd %xmm1, %xmm13
    mulsd %xmm0, %xmm13
    
    movsd 56(%rsp), %xmm0
    subsd %xmm2, %xmm0
    mulsd %xmm13, %xmm0
    addsd 32(%rdx, %r11), %xmm0
    movsd %xmm0, 64(%rsp)   # ps
    
    # Check qs sign
    movsd 56(%rsp), %xmm0
    pxor %xmm13, %xmm13
    ucomisd %xmm13, %xmm0
    jge .hllc_left_star
    
    movsd 48(%rsp), %xmm0
    ucomisd %xmm0, %xmm13
    jl .hllc_right_star
    
    # Right flux (SR < 0)
    movsd 32(%rsi, %r12), %xmm12
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, 72(%rsp)
    
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    mulsd %xmm9, %xmm0
    addsd %xmm12, %xmm0
    movsd %xmm0, 80(%rsp)
    
    movsd 16(%rsi, %r12), %xmm10
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    mulsd %xmm10, %xmm0
    movsd %xmm0, 88(%rsp)
    
    movsd 24(%rsi, %r12), %xmm11
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    mulsd %xmm11, %xmm0
    movsd %xmm0, 96(%rsp)
    
    movsd 32(%rsp), %xmm0
    addsd %xmm12, %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, 104(%rsp)
    
    jmp .store_flux
    
.hllc_right_star:
    # Right star state with S = SR
    movsd 48(%rsp), %xmm0
    subsd %xmm9, %xmm0
    movsd 48(%rsp), %xmm13
    movsd 56(%rsp), %xmm14
    subsd %xmm14, %xmm13
    divsd %xmm13, %xmm0    # r
    
    movsd %xmm8, %xmm13
    mulsd %xmm0, %xmm13
    movsd %xmm13, 72(%rsp)
    
    movsd %xmm8, %xmm13
    mulsd %xmm0, %xmm13
    mulsd 56(%rsp), %xmm13
    movsd %xmm13, 80(%rsp)
    
    movsd %xmm8, %xmm13
    mulsd %xmm10, %xmm13
    mulsd %xmm0, %xmm13
    movsd %xmm13, 88(%rsp)
    
    movsd %xmm8, %xmm13
    mulsd %xmm11, %xmm13
    mulsd %xmm0, %xmm13
    movsd %xmm13, 96(%rsp)
    
    movsd 32(%rsp), %xmm13
    mulsd %xmm0, %xmm13
    
    movsd 64(%rsp), %xmm14
    movsd 56(%rsp), %xmm15
    mulsd %xmm15, %xmm14
    
    movsd 32(%rsi, %r12), %xmm15
    mulsd %xmm9, %xmm15
    subsd %xmm15, %xmm14
    
    movsd 48(%rsp), %xmm15
    movsd 56(%rsp), %xmm1
    subsd %xmm1, %xmm15
    divsd %xmm15, %xmm14
    addsd %xmm14, %xmm13
    movsd %xmm13, 104(%rsp)
    
    # Add SR * (U* - U)
    movsd %xmm8, %xmm13
    mulsd %xmm9, %xmm13
    movsd 72(%rsp), %xmm14
    subsd %xmm8, %xmm14
    movsd 48(%rsp), %xmm15
    mulsd %xmm15, %xmm14
    addsd %xmm14, %xmm13
    movsd %xmm13, 72(%rsp)
    
    movsd %xmm8, %xmm13
    mulsd %xmm9, %xmm13
    mulsd %xmm9, %xmm13
    addsd 32(%rsi, %r12), %xmm13
    movsd 80(%rsp), %xmm14
    movsd %xmm8, %xmm15
    mulsd %xmm9, %xmm15
    subsd %xmm15, %xmm14
    movsd 48(%rsp), %xmm15
    mulsd %xmm15, %xmm14
    addsd %xmm14, %xmm13
    movsd %xmm13, 80(%rsp)
    
    movsd %xmm8, %xmm13
    mulsd %xmm9, %xmm13
    mulsd %xmm10, %xmm13
    movsd 88(%rsp), %xmm14
    movsd %xmm8, %xmm15
    mulsd %xmm10, %xmm15
    subsd %xmm15, %xmm14
    movsd 48(%rsp), %xmm15
    mulsd %xmm15, %xmm14
    addsd %xmm14, %xmm13
    movsd %xmm13, 88(%rsp)
    
    movsd %xmm8, %xmm13
    mulsd %xmm9, %xmm13
    mulsd %xmm11, %xmm13
    movsd 96(%rsp), %xmm14
    movsd %xmm8, %xmm15
    mulsd %xmm11, %xmm15
    subsd %xmm15, %xmm14
    movsd 48(%rsp), %xmm15
    mulsd %xmm15, %xmm14
    addsd %xmm14, %xmm13
    movsd %xmm13, 96(%rsp)
    
    movsd 32(%rsp), %xmm13
    addsd 32(%rsi, %r12), %xmm13
    mulsd %xmm9, %xmm13
    movsd 104(%rsp), %xmm14
    subsd 32(%rsp), %xmm14
    movsd 48(%rsp), %xmm15
    mulsd %xmm15, %xmm14
    addsd %xmm14, %xmm13
    movsd %xmm13, 104(%rsp)
    
    jmp .store_flux
    
.hllc_left_star:
    # Left star state with S = SL
    movsd 40(%rsp), %xmm0
    subsd 8(%rdx, %r11), %xmm0
    movsd 40(%rsp), %xmm13
    movsd 56(%rsp), %xmm14
    subsd %xmm14, %xmm13
    divsd %xmm13, %xmm0    # r
    
    movsd (%rdx, %r11), %xmm1
    movsd %xmm1, %xmm13
    mulsd %xmm0, %xmm13
    movsd %xmm13, 72(%rsp)
    
    movsd %xmm1, %xmm13
    mulsd %xmm0, %xmm13
    mulsd 56(%rsp), %xmm13
    movsd %xmm13, 80(%rsp)
    
    movsd 16(%rdx, %r11), %xmm3
    movsd %xmm1, %xmm13
    mulsd %xmm3, %xmm13
    mulsd %xmm0, %xmm13
    movsd %xmm13, 88(%rsp)
    
    movsd 24(%rdx, %r11), %xmm4
    movsd %xmm1, %xmm13
    mulsd %xmm4, %xmm13
    mulsd %xmm0, %xmm13
    movsd %xmm13, 96(%rsp)
    
    movsd 24(%rsp), %xmm13
    mulsd %xmm0, %xmm13
    
    movsd 64(%rsp), %xmm14
    movsd 56(%rsp), %xmm15
    mulsd %xmm15, %xmm14
    
    movsd 32(%rdx, %r11), %xmm15
    movsd 8(%rdx, %r11), %xmm2
    mulsd %xmm2, %xmm15
    subsd %xmm15, %xmm14
    
    movsd 40(%rsp), %xmm15
    movsd 56(%rsp), %xmm1
    subsd %xmm1, %xmm15
    divsd %xmm15, %xmm14
    addsd %xmm14, %xmm13
    movsd %xmm13, 104(%rsp)
    
    # Add SL * (U* - U)
    movsd (%rdx, %r11), %xmm1
    movsd 8(%rdx, %r11), %xmm2
    movsd 32(%rdx, %r11), %xmm5
    
    movsd %xmm1, %xmm13
    mulsd %xmm2, %xmm13
    movsd 72(%rsp), %xmm14
    subsd %xmm1, %xmm14
    movsd 40(%rsp), %xmm15
    mulsd %xmm15, %xmm14
    addsd %xmm14, %xmm13
    movsd %xmm13, 72(%rsp)
    
    movsd %xmm1, %xmm13
    mulsd %xmm2, %xmm13
    mulsd %xmm2, %xmm13
    addsd %xmm5, %xmm13
    movsd 80(%rsp), %xmm14
    movsd %xmm1, %xmm15
    mulsd %xmm2, %xmm15
    subsd %xmm15, %xmm14
    movsd 40(%rsp), %xmm15
    mulsd %xmm15, %xmm14
    addsd %xmm14, %xmm13
    movsd %xmm13, 80(%rsp)
    
    movsd %xmm1, %xmm13
    mulsd %xmm2, %xmm13
    mulsd %xmm3, %xmm13
    movsd 88(%rsp), %xmm14
    movsd %xmm1, %xmm15
    mulsd %xmm3, %xmm15
    subsd %xmm15, %xmm14
    movsd 40(%rsp), %xmm15
    mulsd %xmm15, %xmm14
    addsd %xmm14, %xmm13
    movsd %xmm13, 88(%rsp)
    
    movsd %xmm1, %xmm13
    mulsd %xmm2, %xmm13
    mulsd %xmm4, %xmm13
    movsd 96(%rsp), %xmm14
    movsd %xmm1, %xmm15
    mulsd %xmm4, %xmm15
    subsd %xmm15, %xmm14
    movsd 40(%rsp), %xmm15
    mulsd %xmm15, %xmm14
    addsd %xmm14, %xmm13
    movsd %xmm13, 96(%rsp)
    
    movsd 24(%rsp), %xmm13
    addsd %xmm5, %xmm13
    mulsd %xmm2, %xmm13
    movsd 104(%rsp), %xmm14
    subsd 24(%rsp), %xmm14
    movsd 40(%rsp), %xmm15
    mulsd %xmm15, %xmm14
    addsd %xmm14, %xmm13
    movsd %xmm13, 104(%rsp)
    
    jmp .store_flux
    
.hllc_left_flux:
    # SL >= 0: use left flux
    movsd (%rdx, %r11), %xmm1
    movsd 8(%rdx, %r11), %xmm2
    movsd 16(%rdx, %r11), %xmm3
    movsd 24(%rdx, %r11), %xmm4
    movsd 32(%rdx, %r11), %xmm5
    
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
    
.store_flux:
    # Store 5 flux components at flux[5*f + v]
    movq %r10, %r11
    imulq $40, %r11
    
    movsd 72(%rsp), %xmm0
    movsd %xmm0, (%r9, %r11)
    movsd 80(%rsp), %xmm0
    movsd %xmm0, 8(%r9, %r11)
    movsd 88(%rsp), %xmm0
    movsd %xmm0, 16(%r9, %r11)
    movsd 96(%rsp), %xmm0
    movsd %xmm0, 24(%r9, %r11)
    movsd 104(%rsp), %xmm0
    movsd %xmm0, 32(%r9, %r11)
    
    incl %r10d
    jmp .loop_face
    
.output_zero:
    movq %r10, %r11
    imulq $40, %r11
    
    pxor %xmm0, %xmm0
    movsd %xmm0, (%r9, %r11)
    movsd %xmm0, 8(%r9, %r11)
    movsd %xmm0, 16(%r9, %r11)
    movsd %xmm0, 24(%r9, %r11)
    movsd %xmm0, 32(%r9, %r11)
    
    incl %r10d
    jmp .loop_face
    
.done:
    addq $256, %rsp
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
