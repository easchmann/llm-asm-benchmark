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
    subq $64, %rsp
    
    # Arguments:
    # rdi = n, rsi = qm, rdx = qp, rcx = shock
    # r8 = hybrid, r9 = tiny
    # 16(%rbp) = flux
    
    movq %rdi, %r15        # n
    movq %rsi, %r12        # qm
    movq %rdx, %r13        # qp
    movq %rcx, %r14        # shock
    movq %r8, %rbx         # hybrid
    movsd %xmm0, -8(%rbp)  # tiny
    
    # Load flux pointer
    movq 16(%rbp), %r11
    
    # Loop over faces 0 to n
    xorq %r10, %r10        # f = 0
.Lface_loop:
    cmpq %r15, %r10
    jg .Ldone
    
    # Get left cell index f-1 (in original indexing)
    movq %r10, %rax
    decq %rax              # f-1
    
    # Compute pointers to left state (qp of cell f-1)
    leaq (%rax,%rax,2), %rcx
    leaq (%rcx,%rcx,2), %rcx  # 7*(f-1+1) = 7*(f)
    leaq (%r13,%rcx,8), %r8   # qp cell f-1
    
    # Compute pointers to right state (qm of cell f)
    movq %r10, %rcx
    incq %rcx
    leaq (%rcx,%rcx,2), %rcx  # 7*(f+1)
    leaq (%r12,%rcx,8), %r9   # qm cell f
    
    # Extract left state: rho_L, u_L, v_L, w_L, p_L, gamma_L, eps_L
    movsd 0(%r8), %xmm0     # rho_L
    movsd 8(%r8), %xmm1     # u_L
    movsd 16(%r8), %xmm2    # v_L
    movsd 24(%r8), %xmm3    # w_L
    movsd 32(%r8), %xmm4    # p_L
    movsd 40(%r8), %xmm5    # gamma_L
    movsd 48(%r8), %xmm6    # eps_L
    
    # Extract right state: rho_R, u_R, v_R, w_R, p_R, gamma_R, eps_R
    movsd 0(%r9), %xmm10    # rho_R
    movsd 8(%r9), %xmm11    # u_R
    movsd 16(%r9), %xmm12   # v_R
    movsd 24(%r9), %xmm13   # w_R
    movsd 32(%r9), %xmm14   # p_R
    movsd 40(%r9), %xmm15   # gamma_R
    movsd 48(%r9), %xmm7    # eps_R
    
    # Check for tiny values
    movsd -8(%rbp), %xmm8   # tiny
    # Check rho_L < tiny, or rho_R < tiny, or p_L < tiny, or p_R < tiny => zero flux
    ucomisd %xmm8, %xmm0
    jb .Lzero_flux
    ucomisd %xmm8, %xmm10
    jb .Lzero_flux
    ucomisd %xmm8, %xmm4
    jb .Lzero_flux
    ucomisd %xmm8, %xmm14
    jb .Lzero_flux
    
    # Check rho <= 0 or p <= 0
    xorpd %xmm9, %xmm9
    ucomisd %xmm9, %xmm0
    jbe .Lzero_flux
    ucomisd %xmm9, %xmm10
    jbe .Lzero_flux
    ucomisd %xmm9, %xmm4
    jbe .Lzero_flux
    ucomisd %xmm9, %xmm14
    jbe .Lzero_flux
    
    # Compute a_L^2 = gamma_L * p_L / rho_L
    mulsd %xmm5, %xmm4     # gamma_L * p_L
    divsd %xmm0, %xmm4     # / rho_L
    sqrtsd %xmm4, %xmm4    # c_L = sqrt(a_L^2)
    
    # Compute a_R^2 = gamma_R * p_R / rho_R
    mulsd %xmm15, %xmm14   # gamma_R * p_R
    divsd %xmm10, %xmm14   # / rho_R
    sqrtsd %xmm14, %xmm14  # c_R = sqrt(a_R^2)
    
    # S_L = min(u_L - c_L, u_R - c_R)
    movsd %xmm1, %xmm2
    subsd %xmm4, %xmm2     # u_L - c_L
    movsd %xmm11, %xmm3
    subsd %xmm14, %xmm3    # u_R - c_R
    minsd %xmm3, %xmm2     # S_L in xmm2
    
    # S_R = max(u_L + c_L, u_R + c_R)
    movsd %xmm1, %xmm3
    addsd %xmm4, %xmm3     # u_L + c_L
    movsd %xmm11, %xmm4
    addsd %xmm14, %xmm4    # u_R + c_R
    maxsd %xmm4, %xmm3     # S_R in xmm3
    
    # Compute E_L = 0.5*rho_L*|u_L|^2 + eps_L
    # |u_L|^2 = u_L^2 + v_L^2 + w_L^2
    movsd %xmm1, %xmm4
    mulsd %xmm1, %xmm4     # u_L^2
    movsd %xmm2, %xmm5
    mulsd %xmm2, %xmm5     # v_L^2 (note xmm2 was overwritten! We need to restore)
    # Oops - need to save v_L, w_L earlier. Let me restructure.
    
    # Actually need to save original v_L, w_L, u_L etc before overwriting
    # Save to stack
    movsd %xmm1, -16(%rbp)  # u_L
    movsd %xmm2, -24(%rbp)  # v_L (but xmm2 was v_L originally, we overwrote it above)
    # Actually xmm2 originally had v_L. But we used xmm2 for u_L - c_L. 
    # Let me redo: I'll save all original values first
    
    # Reset: reload left state from memory again
    movsd 0(%r8), %xmm0     # rho_L
    movsd 8(%r8), %xmm1     # u_L
    movsd 16(%r8), %xmm2    # v_L
    movsd 24(%r8), %xmm3    # w_L
    movsd 32(%r8), %xmm4    # p_L
    movsd 40(%r8), %xmm5    # gamma_L
    movsd 48(%r8), %xmm6    # eps_L
    
    movsd 0(%r9), %xmm10    # rho_R
    movsd 8(%r9), %xmm11    # u_R
    movsd 16(%r9), %xmm12   # v_R
    movsd 24(%r9), %xmm13   # w_R
    movsd 32(%r9), %xmm14   # p_R
    movsd 40(%r9), %xmm15   # gamma_R
    movsd 48(%r9), %xmm7    # eps_R
    
    # Now compute c_L and c_R again
    mulsd %xmm5, %xmm4
    divsd %xmm0, %xmm4
    sqrtsd %xmm4, %xmm4    # c_L
    
    mulsd %xmm15, %xmm14
    divsd %xmm10, %xmm14
    sqrtsd %xmm14, %xmm14  # c_R
    
    # S_L = min(u_L - c_L, u_R - c_R)
    movsd %xmm1, %xmm30
    subsd %xmm4, %xmm30    # u_L - c_L
    movsd %xmm11, %xmm31
    subsd %xmm14, %xmm31   # u_R - c_R
    minsd %xmm31, %xmm30   # S_L in xmm30
    
    # S_R = max(u_L + c_L, u_R + c_R)
    movsd %xmm1, %xmm31
    addsd %xmm4, %xmm31    # u_L + c_L
    movsd %xmm11, %xmm32
    addsd %xmm14, %xmm32   # u_R + c_R
    maxsd %xmm32, %xmm31   # S_R in xmm31
    
    # Compute E_L
    movsd %xmm1, %xmm4
    mulsd %xmm1, %xmm4     # u_L^2
    movsd %xmm2, %xmm5
    mulsd %xmm2, %xmm5     # v_L^2
    movsd %xmm3, %xmm6
    mulsd %xmm3, %xmm6     # w_L^2
    addsd %xmm5, %xmm4
    addsd %xmm6, %xmm4     # |u_L|^2
    mulsd %xmm0, %xmm4     # rho_L * |u_L|^2
    mulsd -8(%rbp), %xmm4  # tiny * ...
    # Wait, that's wrong - we need 0.5, not tiny. Let me fix
    mulsd %xmm4, %xmm5     # 0.5 * rho_L * |u_L|^2 (but xmm5 is 0.5 constant)
    # Actually easier: use 0.5 constant
    movsd .Lhalf(%rip), %xmm5
    mulsd %xmm4, %xmm5     # 0.5 * rho_L*|u_L|^2
    addsd %xmm6, %xmm5     # E_L = 0.5*rho_L*|u_L|^2 + eps_L (xmm6 is eps_L)
    movsd %xmm5, -32(%rbp) # save E_L
    
    # Compute E_R
    movsd %xmm11, %xmm4
    mulsd %xmm11, %xmm4    # u_R^2
    movsd %xmm12, %xmm5
    mulsd %xmm12, %xmm5    # v_R^2
    movsd %xmm13, %xmm6
    mulsd %xmm13, %xmm6    # w_R^2
    addsd %xmm5, %xmm4
    addsd %xmm6, %xmm4     # |u_R|^2
    mulsd %xmm10, %xmm4    # rho_R * |u_R|^2
    movsd .Lhalf(%rip), %xmm5
    mulsd %xmm4, %xmm5     # 0.5*rho_R*|u_R|^2
    addsd %xmm7, %xmm5     # E_R
    movsd %xmm5, -40(%rbp) # save E_R
    
    # Check hybrid and shock flags
    # shock[f-1] and shock[f] (in 0-indexed)
    testq %rbx, %rbx
    jz .Ldo_hllc
    
    # Check shock flag for cell f-1
    movq %r10, %rax
    decq %rax
    movq (%r14,%rax,8), %rax
    testq %rax, %rax
    jnz .Ldo_hlle
    
    # Check shock flag for cell f
    movq %r10, %rax
    movq (%r14,%rax,8), %rax
    testq %rax, %rax
    jnz .Ldo_hlle
    
.Ldo_hllc:
    # Compute q* = (rho_R*u_R*(S_R-u_R) - rho_L*u_L*(S_L-u_L) + p_L - p_R) /
    #             (rho_R*(S_R-u_R) - rho_L*(S_L-u_L))
    
    # Numerator terms
    movsd %xmm31, %xmm4
    subsd %xmm11, %xmm4    # S_R - u_R
    mulsd %xmm10, %xmm4    # rho_R*(S_R-u_R)
    mulsd %xmm11, %xmm4    # * u_R => rho_R*u_R*(S_R-u_R)
    
    movsd %xmm30, %xmm5
    subsd %xmm1, %xmm5    # S_L - u_L
    mulsd %xmm0, %xmm5    # rho_L*(S_L-u_L)
    mulsd %xmm1, %xmm5    # * u_L => rho_L*u_L*(S_L-u_L)
    
    subsd %xmm5, %xmm4    # numerator first part
    
    movsd 32(%r8), %xmm5 # p_L
    movsd 32(%r9), %xmm6 # p_R
    addsd %xmm5, %xmm4    # + p_L
    subsd %xmm6, %xmm4    # - p_R  => numerator in xmm4
    
    # Denominator terms
    movsd %xmm31, %xmm5
    subsd %xmm11, %xmm5  # S_R - u_R
    mulsd %xmm10, %xmm5  # rho_R*(S_R-u_R)
    
    movsd %xmm30, %xmm6
    subsd %xmm1, %xmm6   # S_L - u_L
    mulsd %xmm0, %xmm6   # rho_L*(S_L-u_L)
    
    subsd %xmm6, %xmm5   # denominator in xmm5
    
    # q* = xmm4 / xmm5
    divsd %xmm5, %xmm4   # q* in xmm4
    
    # Determine which region: S_L >= 0
    xorpd %xmm5, %xmm5
    ucomisd %xmm5, %xmm30  # compare S_L with 0
    jae .Lflux_Fl
    
    # S_L < 0, check q* >= 0
    ucomisd %xmm5, %xmm4
    jae .Lflux_Fl_plus_SL_UstarL_minus_Ul
    
    # q* < 0, check S_R >= 0
    ucomisd %xmm5, %xmm31
    jae .Lflux_Fr_plus_SR_UstarR_minus_Ur
    
    # S_R < 0: use F_R
    jmp .Lflux_Fr
    
.Lflux_Fl:
    # Flux = F_L
    # Compute F_L components:
    # F1 = rho_L*u_L
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5   # F1
    movsd %xmm5, 0(%r11) # flux[5*f+0]
    
    # F2 = rho_L*u_L*u_L + p_L
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    mulsd %xmm1, %xmm5   # rho_L*u_L^2
    movsd 32(%r8), %xmm6
    addsd %xmm6, %xmm5   # F2
    movsd %xmm5, 8(%r11)
    
    # F3 = rho_L*u_L*v_L
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    mulsd %xmm2, %xmm5   # F3
    movsd %xmm5, 16(%r11)
    
    # F4 = rho_L*u_L*w_L
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    mulsd %xmm3, %xmm5   # F4
    movsd %xmm5, 24(%r11)
    
    # F5 = (E_L + p_L)*u_L
    movsd -32(%rbp), %xmm5
    movsd 32(%r8), %xmm6
    addsd %xmm6, %xmm5   # E_L + p_L
    mulsd %xmm1, %xmm5   # F5
    movsd %xmm5, 32(%r11)
    jmp .Lnext_face
    
.Lflux_Fl_plus_SL_UstarL_minus_Ul:
    # Compute U_L components: rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L
    # Save q* in xmm4 for later use
    movsd %xmm4, -48(%rbp)  # save q*
    
    # Compute N_L = S_L - u_L
    movsd %xmm30, %xmm5
    subsd %xmm1, %xmm5   # N_L in xmm5
    movsd %xmm5, -56(%rbp)  # save N_L
    
    # Compute D_L = S_L - q*
    movsd %xmm30, %xmm6
    subsd %xmm4, %xmm6   # D_L in xmm6
    
    # rho_s N_s / D_s for density component
    movsd %xmm0, %xmm7
    mulsd %xmm5, %xmm7   # rho_L * N_L
    divsd %xmm6, %xmm7   # rho_L*N_L/D_L  => first component of U*_L
    
    # Also compute for velocity components
    movsd %xmm0, %xmm8
    mulsd %xmm5, %xmm8   # rho_L*N_L
    divsd %xmm6, %xmm8   # same factor
    
    # U*_L[0] = rho_L*N_L/D_L
    movsd %xmm7, %xmm4
    # Keep factor for later
    
    # p* = rho_L*N_L*(q*-u_L) + p_L
    movsd %xmm5, %xmm9
    movsd -48(%rbp), %xmm10
    subsd %xmm1, %xmm10  # q* - u_L
    mulsd %xmm9, %xmm10  # N_L*(q*-u_L)
    mulsd %xmm0, %xmm10  # rho_L*N_L*(q*-u_L)
    movsd 32(%r8), %xmm11
    addsd %xmm11, %xmm10 # p* in xmm10
    
    # U*_L[1] = (rho_L*N_L/D_L)*q*
    movsd %xmm7, %xmm11
    mulsd -48(%rbp), %xmm11  # U*_L[0]*q*
    
    # U*_L[2] = rho_L*v_L*N_L/D_L
    movsd %xmm2, %xmm12
    mulsd %xmm8, %xmm12  # v_L * (rho_L*N_L/D_L)
    
    # U*_L[3] = rho_L*w_L*N_L/D_L
    movsd %xmm3, %xmm13
    mulsd %xmm8, %xmm13  # w_L * factor
    
    # U*_L[4] = (E_L*N_L + p*q* - p_L*u_L)/D_L
    movsd -32(%rbp), %xmm14  # E_L
    mulsd %xmm5, %xmm14       # E_L*N_L
    movsd -48(%rbp), %xmm15   # q*
    mulsd %xmm10, %xmm15      # p*q*
    addsd %xmm15, %xmm14
    movsd 32(%r8), %xmm15
    mulsd %xmm1, %xmm15       # p_L*u_L
    subsd %xmm15, %xmm14
    divsd %xmm6, %xmm14       # /D_L => U*_L[4]
    
    # Now compute F_L components (same as before)
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5   # F1_L
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    movsd 32(%r8), %xmm7
    addsd %xmm7, %xmm6   # F2_L
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm2, %xmm7   # F3_L
    movsd %xmm0, %xmm8
    mulsd %xmm1, %xmm8
    mulsd %xmm3, %xmm8   # F4_L
    movsd -32(%rbp), %xmm9
    movsd 32(%r8), %xmm10
    addsd %xmm10, %xmm9
    mulsd %xmm1, %xmm9   # F5_L
    
    # U_L components
    movsd %xmm0, %xmm10      # U_L0
    movsd %xmm0, %xmm11
    mulsd %xmm1, %xmm11      # U_L1
    movsd %xmm0, %xmm12
    mulsd %xmm2, %xmm12      # U_L2
    movsd %xmm0, %xmm13
    mulsd %xmm3, %xmm13      # U_L3
    movsd -32(%rbp), %xmm14  # U_L4
    
    # Now compute F_L + S_L*(U*_L - U_L)
    # For each component
    movsd %xmm30, %xmm20  # S_L
    movsd %xmm7, %xmm21
    subsd %xmm10, %xmm21
    mulsd %xmm20, %xmm21
    addsd %xmm5, %xmm21   # flux[0]
    movsd %xmm21, 0(%r11)
    
    movsd %xmm11, %xmm21
    subsd %xmm10, %xmm21  # U*L1 - U_L1
    mulsd %xmm20, %xmm21
    addsd %xmm6, %xmm21
    movsd %xmm21, 8(%r11)
    
    movsd %xmm12, %xmm21
    subsd %xmm10, %xmm21
    mulsd %xmm20, %xmm21
    addsd %xmm7, %xmm21
    movsd %xmm21, 16(%r11)
    
    movsd %xmm13, %xmm21
    subsd %xmm10, %xmm21
    mulsd %xmm20, %xmm21
    addsd %xmm8, %xmm21
    movsd %xmm21, 24(%r11)
    
    movsd %xmm14, %xmm21
    subsd %xmm10, %xmm21
    mulsd %xmm20, %xmm21
    addsd %xmm9, %xmm21
    movsd %xmm21, 32(%r11)
    jmp .Lnext_face
    
.Lflux_Fr_plus_SR_UstarR_minus_Ur:
    # Similar to above but for right state
    # Compute q* already in xmm4
    movsd %xmm4, -48(%rbp)  # save q*
    
    # Compute N_R = S_R - u_R
    movsd %xmm31, %xmm5
    subsd %xmm11, %xmm5   # N_R
    movsd %xmm5, -56(%rbp)
    
    # D_R = S_R - q*
    movsd %xmm31, %xmm6
    subsd %xmm4, %xmm6   # D_R
    
    # factor = rho_R*N_R/D_R
    movsd %xmm10, %xmm7
    mulsd %xmm5, %xmm7
    divsd %xmm6, %xmm7   # factor in xmm7
    
    # p* = rho_L*N_L*(q*-u_L) + p_L (same as before)
    # Need N_L = S_L - u_L
    movsd %xmm30, %xmm8
    subsd %xmm1, %xmm8   # N_L
    movsd %xmm0, %xmm9
    mulsd %xmm8, %xmm9
    movsd -48(%rbp), %xmm10
    subsd %xmm1, %xmm10
    mulsd %xmm9, %xmm10
    movsd 32(%r8), %xmm11
    addsd %xmm11, %xmm10  # p* in xmm10
    
    # U*_R components:
    # U*_R[0] = factor
    # U*_R[1] = factor*q*
    movsd %xmm7, %xmm12
    mulsd -48(%rbp), %xmm12
    # U*_R[2] = rho_R*v_R*N_R/D_R
    movsd %xmm12, %xmm13
    # actually v_R * factor
    movsd %xmm12, %xmm14
    # wait, let's do it properly:
    # U*_R[2] = v_R * factor
    movsd %xmm12, %xmm15  # temporary
    mulsd %xmm12, %xmm15  # ??? no.
    # Fix: 
    mulsd %xmm12, %xmm13  # no.
    # Let's just do:
    # U*_R[1] = factor*q*
    # U*_R[2] = factor*v_R
    # U*_R[3] = factor*w_R
    # U*_R[4] = (E_R*N_R + p*q* - p_R*u_R)/D_R
    
    movsd %xmm7, %xmm12   # factor
    mulsd -48(%rbp), %xmm12  # U*_R[1]
    movsd %xmm12, %xmm13   # save U*_R[1]
    movsd %xmm7, %xmm14
    mulsd %xmm12, %xmm14   # v_R * factor
    movsd %xmm7, %xmm15
    mulsd %xmm13, %xmm15   # w_R * factor
    
    # U*_R[4]
    movsd -40(%rbp), %xmm20  # E_R
    mulsd %xmm5, %xmm20       # E_R*N_R
    movsd -48(%rbp), %xmm21
    mulsd %xmm10, %xmm21      # p*q*
    addsd %xmm21, %xmm20
    movsd 32(%r9), %xmm21
    mulsd %xmm11, %xmm21      # p_R*u_R
    subsd %xmm21, %xmm20
    divsd %xmm6, %xmm20       # U*_R[4]
    
    # Now compute U_R
    movsd %xmm10, %xmm21      # rho_R
    movsd %xmm10, %xmm22
    mulsd %xmm11, %xmm22      # rho_R*u_R
    movsd %xmm10, %xmm23
    mulsd %xmm12, %xmm23      # rho_R*v_R
    movsd %xmm10, %xmm24
    mulsd %xmm13, %xmm24      # rho_R*w_R
    movsd -40(%rbp), %xmm25   # E_R
    
    # Compute F_R components
    movsd %xmm10, %xmm26
    mulsd %xmm11, %xmm26      # F1_R
    movsd %xmm10, %xmm27
    mulsd %xmm11, %xmm27
    mulsd %xmm11, %xmm27
    movsd 32(%r9), %xmm28
    addsd %xmm28, %xmm27      # F2_R
    movsd %xmm10, %xmm28
    mulsd %xmm11, %xmm28
    mulsd %xmm12, %xmm28      # F3_R
    movsd %xmm10, %xmm29
    mulsd %xmm11, %xmm29
    mulsd %xmm13, %xmm29      # F4_R
    movsd -40(%rbp), %xmm20
    movsd 32(%r9), %xmm21
    addsd %xmm21, %xmm20
    mulsd %xmm11, %xmm20      # F5_R
    
    # Now compute F_R + S_R*(U*_R - U_R)
    movsd %xmm31, %xmm0   # S_R
    movsd %xmm7, %xmm1
    subsd %xmm21, %xmm1   # U*_R[0] - U_R[0]
    mulsd %xmm0, %xmm1
    addsd %xmm26, %xmm1
    movsd %xmm1, 0(%r11)
    
    movsd %xmm13, %xmm1
    subsd %xmm22, %xmm1
    mulsd %xmm0, %xmm1
    addsd %xmm27, %xmm1
    movsd %xmm1, 8(%r11)
    
    movsd %xmm14, %xmm1
    subsd %xmm23, %xmm1
    mulsd %xmm0, %xmm1
    addsd %xmm28, %xmm1
    movsd %xmm1, 16(%r11)
    
    movsd %xmm15, %xmm1
    subsd %xmm24, %xmm1
    mulsd %xmm0, %xmm1
    addsd %xmm29, %xmm1
    movsd %xmm1, 24(%r11)
    
    movsd %xmm20, %xmm1
    subsd %xmm25, %xmm1
    mulsd %xmm0, %xmm1
    addsd %xmm20, %xmm1
    movsd %xmm1, 32(%r11)
    jmp .Lnext_face
    
.Lflux_Fr:
    # Flux = F_R
    movsd %xmm10, %xmm5
    mulsd %xmm11, %xmm5   # F1_R
    movsd %xmm5, 0(%r11)
    
    movsd %xmm10, %xmm5
    mulsd %xmm11, %xmm5
    mulsd %xmm11, %xmm5
    movsd 32(%r9), %xmm6
    addsd %xmm6, %xmm5   # F2_R
    movsd %xmm5, 8(%r11)
    
    movsd %xmm10, %xmm5
    mulsd %xmm11, %xmm5
    mulsd %xmm12, %xmm5   # F3_R
    movsd %xmm5, 16(%r11)
    
    movsd %xmm10, %xmm5
    mulsd %xmm11, %xmm5
    mulsd %xmm13, %xmm5   # F4_R
    movsd %xmm5, 24(%r11)
    
    movsd -40(%rbp), %xmm5
    movsd 32(%r9), %xmm6
    addsd %xmm6, %xmm5   # E_R + p_R
    mulsd %xmm11, %xmm5  # F5_R
    movsd %xmm5, 32(%r11)
    jmp .Lnext_face
    
.Lflux_Fr_plus_SR_UstarR_minus_Ur_done:
    jmp .Lnext_face
    
.Ldo_hlle:
    # HLLE flux: 
    # F1 = F_L if S_L > 0
    #     F_R if S_R < 0
    #     (S_R*F_L - S_L*F_R + S_R*S_L*(U_R-U_L))/(S_R-S_L) otherwise
    
    # Check S_L > 0
    xorpd %xmm5, %xmm5
    ucomisd %xmm5, %xmm30
    ja .Lhlle_Fl
    
    # Check S_R >= 0? Actually S_L <= 0 and S_R < 0 => F_R
    ucomisd %xmm5, %xmm31
    jb .Lhlle_Fr
    
    # Otherwise compute
    # Need U_R - U_L
    # U_L: rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L
    # U_R: rho_R, rho_R*u_R, rho_R*v_R, rho_R*w_R, E_R
    
    # Compute components
    movsd %xmm10, %xmm4   # rho_R
    subsd %xmm0, %xmm4    # rho_R - rho_L
    
    movsd %xmm10, %xmm5
    mulsd %xmm11, %xmm5   # rho_R*u_R
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6   # rho_L*u_L
    subsd %xmm6, %xmm5   # rho_R*u_R - rho_L*u_L
    
    movsd %xmm10, %xmm6
    mulsd %xmm12, %xmm6   # rho_R*v_R
    movsd %xmm0, %xmm7
    mulsd %xmm2, %xmm7   # rho_L*v_L
    subsd %xmm7, %xmm6   # rho_R*v_R - rho_L*v_L
    
    movsd %xmm10, %xmm7
    mulsd %xmm13, %xmm7   # rho_R*w_R
    movsd %xmm0, %xmm8
    mulsd %xmm3, %xmm8   # rho_L*w_L
    subsd %xmm8, %xmm7   # rho_R*w_R - rho_L*w_L
    
    movsd -40(%rbp), %xmm8   # E_R
    subsd -32(%rbp), %xmm8   # E_R - E_L
    
    # Now compute F_L and F_R components
    # F_L:
    movsd %xmm0, %xmm9
    mulsd %xmm1, %xmm9   # F1_L
    movsd %xmm0, %xmm10
    mulsd %xmm1, %xmm10
    mulsd %xmm1, %xmm10
    movsd 32(%r8), %xmm11
    addsd %xmm11, %xmm10 # F2_L
    movsd %xmm0, %xmm11
    mulsd %xmm1, %xmm11
    mulsd %xmm2, %xmm11  # F3_L
    movsd %xmm0, %xmm12
    mulsd %xmm1, %xmm12
    mulsd %xmm3, %xmm12  # F4_L
    movsd -32(%rbp), %xmm13
    movsd 32(%r8), %xmm14
    addsd %xmm14, %xmm13
    mulsd %xmm1, %xmm13  # F5_L
    
    # F_R:
    movsd %xmm0, %xmm15
    mulsd %xmm11, %xmm15  # F1_R (but xmm11 was overwritten, need careful)
    # Let's just compute F_R from scratch
    movsd 0(%r9), %xmm15  # rho_R
    movsd %xmm15, %xmm16
    mulsd %xmm11, %xmm16  # F1_R
    # Actually I'm getting confused with registers. Let me just use simpler approach.
    
    # Instead of computing F_L and F_R fully, let me compute the result directly.
    # HLLE flux = (S_R*F_L - S_L*F_R + S_R*S_L*(U_R-U_L)) / (S_R-S_L)
    
    # We can compute component by component.
    # First compute coefficients
    movsd %xmm31, %xmm0   # S_R
    movsd %xmm30, %xmm1   # S_L
    
    # Denominator: S_R - S_L
    movsd %xmm0, %xmm2
    subsd %xmm1, %xmm2   # denom in xmm2
    
    # For each component:
    # result = (S_R*F_L_i - S_L*F_R_i + S_R*S_L*(U_R_i-U_L_i)) / denom
    
    # Component 0: 
    # F_L_0 = rho_L*u_L
    movsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3   # S_R*S_L
    
    # Actually easier: compute terms in steps
    # term1 = S_R * F_L_0
    movsd %xmm0, %xmm4   # S_R
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5   # rho_L*u_L (but xmm1 is S_L, need rho_L*u_L)
    # wait I need to be more careful. I'll just compute everything fresh.
    
    # I'll compute for each component:
    # Comp 0:
    movsd %xmm0, %xmm5   # S_R
    movsd %xmm1, %xmm6   # S_L
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7   # S_R*S_L
    
    # F_L_0 = rho_L*u_L
    movsd %xmm0, %xmm8
    mulsd %xmm1, %xmm8   # rho_L*u_L (xmm0 is rho_L, xmm1 is u_L)
    # F_R_0 = rho_R*u_R
    movsd 0(%r9), %xmm9
    mulsd 8(%r9), %xmm9  # rho_R*u_R
    
    # term1 = S_R * F_L_0
    movsd %xmm0, %xmm10  # S_R
    mulsd %xmm8, %xmm10  # S_R*F_L_0
    # term2 = S_L * F_R_0
    movsd %xmm1, %xmm11
    mulsd %xmm9, %xmm11  # S_L*F_R_0
    # term3 = S_R*S_L*(U_R_0-U_L_0)
    movsd %xmm7, %xmm12
    movsd 0(%r9), %xmm13
    subsd %xmm0, %xmm13  # rho_R - rho_L
    mulsd %xmm12, %xmm13 # S_R*S_L*(rho_R-rho_L)
    
    addsd %xmm11, %xmm10
    subsd %xmm11, %xmm10 # Actually need: term1 - term2
    # Let me redo:
    movsd %xmm0, %xmm10
    mulsd %xmm8, %xmm10  # term1 = S_R*F_L_0
    movsd %xmm1, %xmm11
    mulsd %xmm9, %xmm11  # term2 = S_L*F_R_0
    subsd %xmm11, %xmm10 # term1 - term2
    addsd %xmm13, %xmm10 # + term3
    divsd %xmm2, %xmm10  # /denom
    movsd %xmm10, 0(%r11)
    
    # Comp 1: 
    # F_L_1 = rho_L*u_L^2 + p_L
    movsd %xmm0, %xmm8
    mulsd %xmm1, %xmm8  # rho_L*u_L
    mulsd %xmm1, %xmm8  # rho_L*u_L^2
    movsd 32(%r8), %xmm9
    addsd %xmm9, %xmm8  # F_L_1
    # F_R_1
    movsd 0(%r9), %xmm9
    mulsd 8(%r9), %xmm9
    mulsd 8(%r9), %xmm9  # rho_R*u_R^2
    movsd 32(%r9), %xmm10
    addsd %xmm10, %xmm9  # F_R_1
    # U_R_1 - U_L_1
    movsd 0(%r9), %xmm10
    mulsd 8(%r9), %xmm10   # rho_R*u_R
    movsd %xmm0, %xmm11
    mulsd %xmm1, %xmm11    # rho_L*u_L
    subsd %xmm11, %xmm10   # diff
    
    movsd %xmm0, %xmm12
    mulsd %xmm1, %xmm12    # S_R*S_L
    mulsd %xmm10, %xmm12   # S_R*S_L*diff
    
    movsd %xmm0, %xmm13
    mulsd %xmm8, %xmm13   # S_R*F_L_1
    movsd %xmm1, %xmm14
    mulsd %xmm9, %xmm14   # S_L*F_R_1
    subsd %xmm14, %xmm13
    addsd %xmm12, %xmm13
    divsd %xmm2, %xmm13
    movsd %xmm13, 8(%r11)
    
    # Comp 2,3,4 similar pattern
    # Comp 2:
    movsd %xmm0, %xmm8
    mulsd %xmm1, %xmm8  # rho_L*u_L
    mulsd 16(%r8), %xmm8  # rho_L*u_L*v_L = F_L_2
    # F_R_2
    movsd 0(%r9), %xmm9
    mulsd 8(%r9), %xmm9
    mulsd 16(%r9), %xmm9  # rho_R*u_R*v_R
    # diff
    movsd 0(%r9), %xmm10
    mulsd 16(%r9), %xmm10  # rho_R*v_R
    movsd %xmm0, %xmm11
    mulsd 16(%r8), %xmm11  # rho_L*v_L
    subsd %xmm11, %xmm10   # diff
    movsd %xmm0, %xmm12
    mulsd %xmm1, %xmm12
    mulsd %xmm10, %xmm12   # S_R*S_L*diff
    movsd %xmm0, %xmm13
    mulsd %xmm8, %xmm13
    movsd %xmm1, %xmm14
    mulsd %xmm9, %xmm14
    subsd %xmm14, %xmm13
    addsd %xmm12, %xmm13
    divsd %xmm2, %xmm13
    movsd %xmm13, 16(%r11)
    
    # Comp 3:
    movsd %xmm0, %xmm8
    mulsd %xmm1, %xmm8
    mulsd 24(%r8), %xmm8  # F_L_3
    movsd 0(%r9), %xmm9
    mulsd 8(%r9), %xmm9
    mulsd 24(%r9), %xmm9  # F_R_3
    movsd 0(%r9), %xmm10
    mulsd 24(%r9), %xmm10 # rho_R*w_R
    movsd %xmm0, %xmm11
    mulsd 24(%r8), %xmm11 # rho_L*w_L
    subsd %xmm11, %xmm10  # diff
    movsd %xmm0, %xmm12
    mulsd %xmm1, %xmm12
    mulsd %xmm10, %xmm12
    movsd %xmm0, %xmm13
    mulsd %xmm8, %xmm13
    movsd %xmm1, %xmm14
    mulsd %xmm9, %xmm14
    subsd %xmm14, %xmm13
    addsd %xmm12, %xmm13
    divsd %xmm2, %xmm13
    movsd %xmm13, 24(%r11)
    
    # Comp 4:
    movsd -32(%rbp), %xmm8   # E_L
    movsd 32(%r8), %xmm9
    addsd %xmm9, %xmm8
    mulsd %xmm1, %xmm8   # F_L_4
    movsd -40(%rbp), %xmm9   # E_R
    movsd 32(%r9), %xmm10
    addsd %xmm10, %xmm9
    mulsd 8(%r9), %xmm9  # F_R_4
    movsd -40(%rbp), %xmm10
    subsd -32(%rbp), %xmm10  # E_R-E_L (diff)
    movsd %xmm0, %xmm11
    mulsd %xmm1, %xmm11
    mulsd %xmm10, %xmm11
    movsd %xmm0, %xmm12
    mulsd %xmm8, %xmm12
    movsd %xmm1, %xmm13
    mulsd %xmm9, %xmm13
    subsd %xmm13, %xmm12
    addsd %xmm11, %xmm12
    divsd %xmm2, %xmm12
    movsd %xmm12, 32(%r11)
    jmp .Lnext_face
    
.Lhlle_Fl:
    # Flux = F_L
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5   # F1
    movsd %xmm5, 0(%r11)
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    mulsd %xmm1, %xmm5
    movsd 32(%r8), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 8(%r11)
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    mulsd %xmm2, %xmm5
    movsd %xmm5, 16(%r11)
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm5, 24(%r11)
    movsd -32(%rbp), %xmm5
    movsd 32(%r8), %xmm6
    addsd %xmm6, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, 32(%r11)
    jmp .Lnext_face
    
.Lhlle_Fr:
    # Flux = F_R
    movsd %xmm10, %xmm5
    mulsd %xmm11, %xmm5
    movsd %xmm5, 0(%r11)
    movsd %xmm10, %xmm5
    mulsd %xmm11, %xmm5
    mulsd %xmm11, %xmm5
    movsd 32(%r9), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 8(%r11)
    movsd %xmm10, %xmm5
    mulsd %xmm11, %xmm5
    mulsd %xmm12, %xmm5
    movsd %xmm5, 16(%r11)
    movsd %xmm10, %xmm5
    mulsd %xmm11, %xmm5
    mulsd %xmm13, %xmm5
    movsd %xmm5, 24(%r11)
    movsd -40(%rbp), %xmm5
    movsd 32(%r9), %xmm6
    addsd %xmm6, %xmm5
    mulsd %xmm11, %xmm5
    movsd %xmm5, 32(%r11)
    jmp .Lnext_face
    
.Lzero_flux:
    # Write zeros
    movq $0, 0(%r11)
    movq $0, 8(%r11)
    movq $0, 16(%r11)
    movq $0, 24(%r11)
    movq $0, 32(%r11)
    
.Lnext_face:
    addq $40, %r11       # advance flux pointer by 5 doubles
    incq %r10            # f++
    jmp .Lface_loop
    
.Ldone:
    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.Lhalf: .double 0.5
