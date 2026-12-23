.global spark_riemann
.text
spark_riemann:
    pushq %rbp
    movq %rsp, %rbp
    subq $512, %rsp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %r12        # n
    movq %rsi, %r13        # qm
    movq %rdx, %r14        # qp
    movq %rcx, %r10        # shock
    movq %r8, %rbx         # hybrid
    movsd %xmm0, -8(%rbp)  # Save tiny on stack
    movq %r9, %r11         # flux (7th argument on stack in System V AMD64 ABI)
    
    # Store 0.5 for later use
    movsd $0.5, %xmm0
    movsd %xmm0, -552(%rbp) # Store 0.5
    
    xorq %r15, %r15        # f = 0
    
.loop_faces:
    cmpq %r12, %r15
    jg .done
    
    # Calculate indices for left and right cells
    # Left cell: f-1, index in array is f-1+1 = f
    # Right cell: f, index in array is f+1
    
    movq %r15, %rax
    imulq $7, %rax         # Left state index (cell f-1, array index f)
    
    movq %r15, %rcx
    addq $1, %rcx
    imulq $7, %rcx         # Right state index (cell f, array index f+1)
    
    # Load left state from qp[7*f+v]
    movsd (%r14,%rax,8), %xmm1       # rho_L
    movsd 8(%r14,%rax,8), %xmm2      # u_L
    movsd 16(%r14,%rax,8), %xmm3     # v_L
    movsd 24(%r14,%rax,8), %xmm4     # w_L
    movsd 32(%r14,%rax,8), %xmm5     # p_L
    movsd 40(%r14,%rax,8), %xmm6     # gamma_L
    movsd 48(%r14,%rax,8), %xmm7     # eps_L
    
    # Load right state from qm[7*(f+1)+v]
    movsd (%r13,%rcx,8), %xmm8        # rho_R
    movsd 8(%r13,%rcx,8), %xmm9       # u_R
    movsd 16(%r13,%rcx,8), %xmm10     # v_R
    movsd 24(%r13,%rcx,8), %xmm11     # w_R
    movsd 32(%r13,%rcx,8), %xmm12     # p_R
    movsd 40(%r13,%rcx,8), %xmm13     # gamma_R
    movsd 48(%r13,%rcx,8), %xmm14     # eps_R
    
    movsd -8(%rbp), %xmm0  # Load tiny
    
    # Check if any value is invalid: 0 < rho < tiny or 0 < p < tiny
    xorpd %xmm15, %xmm15
    
    # Check rho_L
    ucomisd %xmm15, %xmm1           # Compare rho_L with 0
    jbe .write_zero_flux             # If rho_L <= 0, write zero
    
    ucomisd %xmm0, %xmm1             # Compare rho_L with tiny
    jb .write_zero_flux              # If rho_L < tiny, write zero
    
    # Check p_L
    ucomisd %xmm15, %xmm5           # Compare p_L with 0
    jbe .write_zero_flux             # If p_L <= 0, write zero
    
    ucomisd %xmm0, %xmm5             # Compare p_L with tiny
    jb .write_zero_flux              # If p_L < tiny, write zero
    
    # Check rho_R
    ucomisd %xmm15, %xmm8           # Compare rho_R with 0
    jbe .write_zero_flux             # If rho_R <= 0, write zero
    
    ucomisd %xmm0, %xmm8             # Compare rho_R with tiny
    jb .write_zero_flux              # If rho_R < tiny, write zero
    
    # Check p_R
    ucomisd %xmm15, %xmm12          # Compare p_R with 0
    jbe .write_zero_flux             # If p_R <= 0, write zero
    
    ucomisd %xmm0, %xmm12            # Compare p_R with tiny
    jb .write_zero_flux              # If p_R < tiny, write zero
    
    # Stack layout for temporaries (relative to %rbp):
    # -16: c_L
    # -24: c_R
    # -32: S_L
    # -40: S_R
    # -48: E_L
    # -56: E_R
    # -64: q*
    # -72: N_L
    # -80: N_R
    # -88: D_L
    # -96: D_R
    # -104: p*
    # -112: flux_L[0]
    # -152: flux_R[0]
    # -192: U_L[0]
    # -232: U_R[0]
    # -272: U*_L[0]
    # -312: U*_R[0]
    # -552: 0.5
    
    # Calculate sound speeds
    # a_L^2 = gamma_L * p_L / rho_L
    movsd %xmm6, %xmm0             # gamma_L
    mulsd %xmm5, %xmm0             # gamma_L * p_L
    divsd %xmm1, %xmm0             # a_L^2
    sqrtsd %xmm0, %xmm0            # c_L = sqrt(a_L^2)
    movsd %xmm0, -16(%rbp)          # Save c_L
    
    # a_R^2 = gamma_R * p_R / rho_R
    movsd %xmm13, %xmm0            # gamma_R
    mulsd %xmm12, %xmm0            # gamma_R * p_R
    divsd %xmm8, %xmm0             # a_R^2
    sqrtsd %xmm0, %xmm0            # c_R = sqrt(a_R^2)
    movsd %xmm0, -24(%rbp)          # Save c_R
    
    # S_L = min(u_L - c_L, u_R - c_R)
    movsd -16(%rbp), %xmm0          # c_L
    movsd %xmm2, %xmm13            # u_L
    subsd %xmm0, %xmm13            # u_L - c_L
    
    movsd -24(%rbp), %xmm0          # c_R
    movsd %xmm9, %xmm14            # u_R
    subsd %xmm0, %xmm14            # u_R - c_R
    
    ucomisd %xmm14, %xmm13
    jbe .sl_is_left
    movsd %xmm14, %xmm13
.sl_is_left:
    movsd %xmm13, -32(%rbp)         # Save S_L
    
    # S_R = max(u_L + c_L, u_R + c_R)
    movsd -16(%rbp), %xmm0          # c_L
    movsd %xmm2, %xmm13            # u_L
    addsd %xmm0, %xmm13            # u_L + c_L
    
    movsd -24(%rbp), %xmm0          # c_R
    movsd %xmm9, %xmm14            # u_R
    addsd %xmm0, %xmm14            # u_R + c_R
    
    ucomisd %xmm14, %xmm13
    jae .sr_is_left
    movsd %xmm14, %xmm13
.sr_is_left:
    movsd %xmm13, -40(%rbp)         # Save S_R
    
    # Calculate E_L = 0.5 * rho_L * |u_L|^2 + eps_L
    movsd %xmm2, %xmm0             # u_L
    mulsd %xmm0, %xmm0             # u_L^2
    movsd %xmm3, %xmm13            # v_L
    mulsd %xmm13, %xmm13           # v_L^2
    addsd %xmm13, %xmm0            # u_L^2 + v_L^2
    movsd %xmm4, %xmm13            # w_L
    mulsd %xmm13, %xmm13           # w_L^2
    addsd %xmm13, %xmm0            # |u_L|^2
    mulsd %xmm1, %xmm0             # rho_L * |u_L|^2
    movsd -552(%rbp), %xmm13       # 0.5
    mulsd %xmm13, %xmm0            # 0.5 * rho_L * |u_L|^2
    addsd %xmm7, %xmm0             # E_L
    movsd %xmm0, -48(%rbp)          # Save E_L
    
    # Calculate E_R = 0.5 * rho_R * |u_R|^2 + eps_R
    movsd %xmm9, %xmm0             # u_R
    mulsd %xmm0, %xmm0             # u_R^2
    movsd %xmm10, %xmm13           # v_R
    mulsd %xmm13, %xmm13           # v_R^2
    addsd %xmm13, %xmm0            # u_R^2 + v_R^2
    movsd %xmm11, %xmm13           # w_R
    mulsd %xmm13, %xmm13           # w_R^2
    addsd %xmm13, %xmm0            # |u_R|^2
    mulsd %xmm8, %xmm0             # rho_R * |u_R|^2
    movsd -552(%rbp), %xmm13       # 0.5
    mulsd %xmm13, %xmm0            # 0.5 * rho_R * |u_R|^2
    addsd %xmm14, %xmm0            # E_R (xmm14 still has eps_R? No, reload)
    movsd 48(%r13,%rcx,8), %xmm13  # eps_R
    addsd %xmm13, %xmm0            # E_R
    movsd %xmm0, -56(%rbp)          # Save E_R
    
    # Calculate q* = (rho_R u_R (S_R - u_R) - rho_L u_L (S_L - u_L) + p_L - p_R) / (rho_R (S_R - u_R) - rho_L (S_L - u_L))
    movsd -32(%rbp), %xmm0          # S_L
    subsd %xmm2, %xmm0             # S_L - u_L (xmm0 = N_L)
    movsd %xmm0, -72(%rbp)          # Save N_L
    
    movsd -40(%rbp), %xmm0          # S_R
    subsd %xmm9, %xmm0             # S_R - u_R (xmm0 = N_R)
    movsd %xmm0, -80(%rbp)          # Save N_R
    
    # numerator = rho_R u_R N_R - rho_L u_L N_L + p_L - p_R
    movsd %xmm8, %xmm0             # rho_R
    mulsd %xmm9, %xmm0             # rho_R * u_R
    movsd -80(%rbp), %xmm13        # N_R
    mulsd %xmm13, %xmm0            # rho_R u_R N_R
    
    movsd %xmm1, %xmm13            # rho_L
    mulsd %xmm2, %xmm13            # rho_L * u_L
    movsd -72(%rbp), %xmm14        # N_L
    mulsd %xmm14, %xmm13           # rho_L u_L N_L
    
    subsd %xmm13, %xmm0            # rho_R u_R N_R - rho_L u_L N_L
    addsd %xmm5, %xmm0             # + p_L
    subsd %xmm12, %xmm0            # - p_R (xmm0 = numerator)
    
    # denominator = rho_R N_R - rho_L N_L
    movsd %xmm8, %xmm13            # rho_R
    movsd -80(%rbp), %xmm14        # N_R
    mulsd %xmm14, %xmm13           # rho_R * N_R
    movsd %xmm1, %xmm14            # rho_L
    movsd -72(%rbp), %xmm15        # N_L
    mulsd %xmm15, %xmm14           # rho_L * N_L
    subsd %xmm14, %xmm13           # rho_R N_R - rho_L N_L (xmm13 = denominator)
    
    divsd %xmm13, %xmm0            # q* = numerator / denominator
    movsd %xmm0, -64(%rbp)          # Save q*
    
    # Calculate D_L = S_L - q* and D_R = S_R - q*
    movsd -32(%rbp), %xmm0          # S_L
    movsd -64(%rbp), %xmm13        # q*
    subsd %xmm13, %xmm0            # D_L
    movsd %xmm0, -88(%rbp)          # Save D_L
    
    movsd -40(%rbp), %xmm0          # S_R
    subsd %xmm13, %xmm0            # D_R
    movsd %xmm0, -96(%rbp)          # Save D_R
    
    # Calculate p* = rho_L N_L (q* - u_L) + p_L
    movsd %xmm1, %xmm0             # rho_L
    movsd -72(%rbp), %xmm13        # N_L
    mulsd %xmm13, %xmm0            # rho_L * N_L
    movsd -64(%rbp), %xmm13        # q*
    subsd %xmm2, %xmm13            # q* - u_L
    mulsd %xmm13, %xmm0            # rho_L N_L (q* - u_L)
    addsd %xmm5, %xmm0             # + p_L (xmm0 = p*)
    movsd %xmm0, -104(%rbp)         # Save p*
    
    # Calculate F_L = (rho_L u_L, rho_L u_L u_L + p_L, rho_L u_L v_L, rho_L u_L w_L, (E_L + p_L) u_L)
    movsd %xmm1, %xmm0             # rho_L
    mulsd %xmm2, %xmm0             # rho_L u_L
    movsd %xmm0, -112(%rbp)         # F_L[0]
    
    movsd %xmm0, %xmm13            # rho_L u_L
    mulsd %xmm2, %xmm13            # rho_L u_L u_L
    addsd %xmm5, %xmm13            # + p_L
    movsd %xmm13, -120(%rbp)        # F_L[1]
    
    movsd %xmm0, %xmm13            # rho_L u_L
    mulsd %xmm3, %xmm13            # rho_L u_L v_L
    movsd %xmm13, -128(%rbp)        # F_L[2]
    
    movsd %xmm0, %xmm13            # rho_L u_L
    mulsd %xmm4, %xmm13            # rho_L u_L w_L
    movsd %xmm13, -136(%rbp)        # F_L[3]
    
    movsd -48(%rbp), %xmm13        # E_L
    addsd %xmm5, %xmm13            # E_L + p_L
    mulsd %xmm2, %xmm13            # (E_L + p_L) u_L
    movsd %xmm13, -144(%rbp)        # F_L[4]
    
    # Calculate F_R = (rho_R u_R, rho_R u_R u_R + p_R, rho_R u_R v_R, rho_R u_R w_R, (E_R + p_R) u_R)
    movsd %xmm8, %xmm0             # rho_R
    mulsd %xmm9, %xmm0             # rho_R u_R
    movsd %xmm0, -152(%rbp)         # F_R[0]
    
    movsd %xmm0, %xmm13            # rho_R u_R
    mulsd %xmm9, %xmm13            # rho_R u_R u_R
    addsd %xmm12, %xmm13           # + p_R
    movsd %xmm13, -160(%rbp)        # F_R[1]
    
    movsd %xmm0, %xmm13            # rho_R u_R
    mulsd %xmm10, %xmm13           # rho_R u_R v_R
    movsd %xmm13, -168(%rbp)        # F_R[2]
    
    movsd %xmm0, %xmm13            # rho_R u_R
    mulsd %xmm11, %xmm13           # rho_R u_R w_R
    movsd %xmm13, -176(%rbp)        # F_R[3]
    
    movsd -56(%rbp), %xmm13        # E_R
    addsd %xmm12, %xmm13           # E_R + p_R
    mulsd %xmm9, %xmm13            # (E_R + p_R) u_R
    movsd %xmm13, -184(%rbp)        # F_R[4]
    
    # Calculate U_L = (rho_L, rho_L u_L, rho_L v_L, rho_L w_L, E_L)
    movsd %xmm1, -192(%rbp)         # U_L[0] = rho_L
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0             # rho_L u_L
    movsd %xmm0, -200(%rbp)         # U_L[1]
    movsd %xmm1, %xmm0
    mulsd %xmm3, %xmm0             # rho_L v_L
    movsd %xmm0, -208(%rbp)         # U_L[2]
    movsd %xmm1, %xmm0
    mulsd %xmm4, %xmm0             # rho_L w_L
    movsd %xmm0, -216(%rbp)         # U_L[3]
    movsd -48(%rbp), %xmm0
    movsd %xmm0, -224(%rbp)         # U_L[4]
    
    # Calculate U_R = (rho_R, rho_R u_R, rho_R v_R, rho_R w_R, E_R)
    movsd %xmm8, -232(%rbp)         # U_R[0] = rho_R
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0             # rho_R u_R
    movsd %xmm0, -240(%rbp)         # U_R[1]
    movsd %xmm8, %xmm0
    mulsd %xmm10, %xmm0            # rho_R v_R
    movsd %xmm0, -248(%rbp)         # U_R[2]
    movsd %xmm8, %xmm0
    mulsd %xmm11, %xmm0            # rho_R w_R
    movsd %xmm0, -256(%rbp)         # U_R[3]
    movsd -56(%rbp), %xmm0
    movsd %xmm0, -264(%rbp)         # U_R[4]
    
    # Calculate U*_L = (rho_L N_L / D_L, (rho_L N_L / D_L) q*, rho_L v_L N_L / D_L, rho_L w_L N_L / D_L, (E_L N_L + p* q* - p_L u_L) / D_L)
    movsd %xmm1, %xmm0             # rho_L
    movsd -72(%rbp), %xmm13        # N_L
    mulsd %xmm13, %xmm0            # rho_L N_L
    movsd -88(%rbp), %xmm13        # D_L
    divsd %xmm13, %xmm0            # rho_L N_L / D_L
    movsd %xmm0, -272(%rbp)         # U*_L[0]
    
    movsd %xmm0, %xmm13            # rho_L N_L / D_L
    movsd -64(%rbp), %xmm14        # q*
    mulsd %xmm14, %xmm13           # (rho_L N_L / D_L) * q*
    movsd %xmm13, -280(%rbp)        # U*_L[1]
    
    movsd %xmm1, %xmm0             # rho_L
    movsd %xmm3, %xmm13            # v_L
    mulsd %xmm13, %xmm0            # rho_L v_L
    movsd -72(%rbp), %xmm13        # N_L
    mulsd %xmm13, %xmm0            # rho_L v_L N_L
    movsd -88(%rbp), %xmm13        # D_L
    divsd %xmm13, %xmm0            # rho_L v_L N_L / D_L
    movsd %xmm0, -288(%rbp)         # U*_L[2]
    
    movsd %xmm1, %xmm0             # rho_L
    movsd %xmm4, %xmm13            # w_L
    mulsd %xmm13, %xmm0            # rho_L w_L
    movsd -72(%rbp), %xmm13        # N_L
    mulsd %xmm13, %xmm0            # rho_L w_L N_L
    movsd -88(%rbp), %xmm13        # D_L
    divsd %xmm13, %xmm0            # rho_L w_L N_L / D_L
    movsd %xmm0, -296(%rbp)         # U*_L[3]
    
    movsd -48(%rbp), %xmm0         # E_L
    movsd -72(%rbp), %xmm13        # N_L
    mulsd %xmm13, %xmm0            # E_L N_L
    movsd -104(%rbp), %xmm13       # p*
    movsd -64(%rbp), %xmm14        # q*
    mulsd %xmm14, %xmm13           # p* q*
    addsd %xmm13, %xmm0            # E_L N_L + p* q*
    movsd %xmm5, %xmm13            # p_L
    mulsd %xmm2, %xmm13            # p_L u_L
    subsd %xmm13, %xmm0            # E_L N_L + p* q* - p_L u_L
    movsd -88(%rbp), %xmm13        # D_L
    divsd %xmm13, %xmm0            # divide by D_L
    movsd %xmm0, -304(%rbp)         # U*_L[4]
    
    # Calculate U*_R = (rho_R N_R / D_R, (rho_R N_R / D_R) q*, rho_R v_R N_R / D_R, rho_R w_R N_R / D_R, (E_R N_R + p* q* - p_R u_R) / D_R)
    movsd %xmm8, %xmm0             # rho_R
    movsd -80(%rbp), %xmm13        # N_R
    mulsd %xmm13, %xmm0            # rho_R N_R
    movsd -96(%rbp), %xmm13        # D_R
    divsd %xmm13, %xmm0            # rho_R N_R / D_R
    movsd %xmm0, -312(%rbp)         # U*_R[0]
    
    movsd %xmm0, %xmm13            # rho_R N_R / D_R
    movsd -64(%rbp), %xmm14        # q*
    mulsd %xmm14, %xmm13           # (rho_R N_R / D_R) * q*
    movsd %xmm13, -320(%rbp)        # U*_R[1]
    
    movsd %xmm8, %xmm0             # rho_R
    movsd %xmm10, %xmm13           # v_R
    mulsd %xmm13, %xmm0            # rho_R v_R
    movsd -80(%rbp), %xmm13        # N_R
    mulsd %xmm13, %xmm0            # rho_R v_R N_R
    movsd -96(%rbp), %xmm13        # D_R
    divsd %xmm13, %xmm0            # rho_R v_R N_R / D_R
    movsd %xmm0, -328(%rbp)         # U*_R[2]
    
    movsd %xmm8, %xmm0             # rho_R
    movsd %xmm11, %xmm13           # w_R
    mulsd %xmm13, %xmm0            # rho_R w_R
    movsd -80(%rbp), %xmm13        # N_R
    mulsd %xmm13, %xmm0            # rho_R w_R N_R
    movsd -96(%rbp), %xmm13        # D_R
    divsd %xmm13, %xmm0            # rho_R w_R N_R / D_R
    movsd %xmm0, -336(%rbp)         # U*_R[3]
    
    movsd -56(%rbp), %xmm0         # E_R
    movsd -80(%rbp), %xmm13        # N_R
    mulsd %xmm13, %xmm0            # E_R N_R
    movsd -104(%rbp), %xmm13       # p*
    movsd -64(%rbp), %xmm14        # q*
    mulsd %xmm14, %xmm13           # p* q*
    addsd %xmm13, %xmm0            # E_R N_R + p* q*
    movsd %xmm12, %xmm13           # p_R
    mulsd %xmm9, %xmm13            # p_R u_R
    subsd %xmm13, %xmm0            # E_R N_R + p* q* - p_R u_R
    movsd -96(%rbp), %xmm13        # D_R
    divsd %xmm13, %xmm0            # divide by D_R
    movsd %xmm0, -344(%rbp)         # U*_R[4]
    
    # Check if we should use HLLE
    # HLLE if hybrid != 0 and (shock[f] or shock[f+1])
    movq %rbx, %rax                 # hybrid
    testq %rax, %rax
    jz .use_hllc
    
    # Check shock flags
    movq %r15, %rax
    addq $1, %rax                   # f+1
    movq (%r10,%rax,8), %rsi        # shock[f+1]
    testq %rsi, %rsi
    jnz .use_hlle
    
    movq %r15, %rax                 # f
    movq (%r10,%rax,8), %rsi        # shock[f]
    testq %rsi, %rsi
    jz .use_hllc
    
.use_hlle:
    # F_HLLE calculation
    movsd -32(%rbp), %xmm0          # S_L
    xorpd %xmm13, %xmm13
    ucomisd %xmm13, %xmm0           # S_L > 0?
    jg .hlle_fl_only
    
    movsd -40(%rbp), %xmm0          # S_R
    ucomisd %xmm13, %xmm0           # S_R < 0?
    jl .hlle_fr_only
    
    # F_HLLE = (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L)
    # This is complex, do component by component
    movsd -32(%rbp), %xmm0          # S_L
    movsd -40(%rbp), %xmm1          # S_R
    
    # For each component v:
    # flux[5*f+v] = (S_R * F_L[v] - S_L * F_R[v] + S_R * S_L * (U_R[v] - U_L[v])) / (S_R - S_L)
    
    movq %r15, %rax
    imulq $5, %rax
    
    # v = 0
    movsd -112(%rbp), %xmm2        # F_L[0]
    mulsd %xmm1, %xmm2             # S_R * F_L[0]
    movsd -152(%rbp), %xmm3        # F_R[0]
    mulsd %xmm0, %xmm3             # S_L * F_R[0]
    subsd %xmm3, %xmm2             # S_R * F_L[0] - S_L * F_R[0]
    
    movsd -232(%rbp), %xmm3        # U_R[0]
    subsd -192(%rbp), %xmm3        # U_R[0] - U_L[0]
    movsd %xmm1, %xmm14            # S_R
    movsd %xmm0, %xmm15            # S_L
    mulsd %xmm15, %xmm14           # S_R * S_L
    mulsd %xmm14, %xmm3            # S_R * S_L * (U_R[0] - U_L[0])
    addsd %xmm3, %xmm2             # numerator
    
    movsd %xmm1, %xmm3             # S_R
    subsd %xmm0, %xmm3             # S_R - S_L
    divsd %xmm3, %xmm2             # divide by denominator
    movsd %xmm2, (%r11,%rax,8)
    
    # v = 1
    movsd -120(%rbp), %xmm2        # F_L[1]
    movsd -40(%rbp), %xmm1         # S_R
    mulsd %xmm1, %xmm2             # S_R * F_L[1]
    movsd -160(%rbp), %xmm3        # F_R[1]
    movsd -32(%rbp), %xmm0         # S_L
    mulsd %xmm0, %xmm3             # S_L * F_R[1]
    subsd %xmm3, %xmm2             # S_R * F_L[1] - S_L * F_R[1]
    
    movsd -240(%rbp), %xmm3        # U_R[1]
    subsd -200(%rbp), %xmm3        # U_R[1] - U_L[1]
    movsd %xmm1, %xmm4             # S_R
    mulsd %xmm0, %xmm4             # S_R * S_L
    mulsd %xmm4, %xmm3             # S_R * S_L * (U_R[1] - U_L[1])
    addsd %xmm3, %xmm2             # numerator
    
    movsd %xmm1, %xmm3             # S_R
    subsd %xmm0, %xmm3             # S_R - S_L
    divsd %xmm3, %xmm2             # divide by denominator
    movsd %xmm2, 8(%r11,%rax,8)
    
    # v = 2
    movsd -128(%rbp), %xmm2        # F_L[2]
    movsd -40(%rbp), %xmm1         # S_R
    mulsd %xmm1, %xmm2             # S_R * F_L[2]
    movsd -168(%rbp), %xmm3        # F_R[2]
    movsd -32(%rbp), %xmm0         # S_L
    mulsd %xmm0, %xmm3             # S_L * F_R[2]
    subsd %xmm3, %xmm2             # S_R * F_L[2] - S_L * F_R[2]
    
    movsd -248(%rbp), %xmm3        # U_R[2]
    subsd -208(%rbp), %xmm3        # U_R[2] - U_L[2]
    movsd %xmm1, %xmm4             # S_R
    mulsd %xmm0, %xmm4             # S_R * S_L
    mulsd %xmm4, %xmm3             # S_R * S_L * (U_R[2] - U_L[2])
    addsd %xmm3, %xmm2             # numerator
    
    movsd %xmm1, %xmm3             # S_R
    subsd %xmm0, %xmm3             # S_R - S_L
    divsd %xmm3, %xmm2             # divide by denominator
    movsd %xmm2, 16(%r11,%rax,8)
    
    # v = 3
    movsd -136(%rbp), %xmm2        # F_L[3]
    movsd -40(%rbp), %xmm1         # S_R
    mulsd %xmm1, %xmm2             # S_R * F_L[3]
    movsd -176(%rbp), %xmm3        # F_R[3]
    movsd -32(%rbp), %xmm0         # S_L
    mulsd %xmm0, %xmm3             # S_L * F_R[3]
    subsd %xmm3, %xmm2             # S_R * F_L[3] - S_L * F_R[3]
    
    movsd -256(%rbp), %xmm3        # U_R[3]
    subsd -216(%rbp), %xmm3        # U_R[3] - U_L[3]
    movsd %xmm1, %xmm4             # S_R
    mulsd %xmm0, %xmm4             # S_R * S_L
    mulsd %xmm4, %xmm3             # S_R * S_L * (U_R[3] - U_L[3])
    addsd %xmm3, %xmm2             # numerator
    
    movsd %xmm1, %xmm3             # S_R
    subsd %xmm0, %xmm3             # S_R - S_L
    divsd %xmm3, %xmm2             # divide by denominator
    movsd %xmm2, 24(%r11,%rax,8)
    
    # v = 4
    movsd -144(%rbp), %xmm2        # F_L[4]
    movsd -40(%rbp), %xmm1         # S_R
    mulsd %xmm1, %xmm2             # S_R * F_L[4]
    movsd -184(%rbp), %xmm3        # F_R[4]
    movsd -32(%rbp), %xmm0         # S_L
    mulsd %xmm0, %xmm3             # S_L * F_R[4]
    subsd %xmm3, %xmm2             # S_R * F_L[4] - S_L * F_R[4]
    
    movsd -264(%rbp), %xmm3        # U_R[4]
    subsd -224(%rbp), %xmm3        # U_R[4] - U_L[4]
    movsd %xmm1, %xmm4             # S_R
    mulsd %xmm0, %xmm4             # S_R * S_L
    mulsd %xmm4, %xmm3             # S_R * S_L * (U_R[4] - U_L[4])
    addsd %xmm3, %xmm2             # numerator
    
    movsd %xmm1, %xmm3             # S_R
    subsd %xmm0, %xmm3             # S_R - S_L
    divsd %xmm3, %xmm2             # divide by denominator
    movsd %xmm2, 32(%r11,%rax,8)
    
    incq %r15
    jmp .loop_faces
    
.hlle_fl_only:
    movq %r15, %rax
    imulq $5, %rax
    movsd -112(%rbp), %xmm0
    movsd %xmm0, (%r11,%rax,8)
    movsd -120(%rbp), %xmm0
    movsd %xmm0, 8(%r11,%rax,8)
    movsd -128(%rbp), %xmm0
    movsd %xmm0, 16(%r11,%rax,8)
    movsd -136(%rbp), %xmm0
    movsd %xmm0, 24(%r11,%rax,8)
    movsd -144(%rbp), %xmm0
    movsd %xmm0, 32(%r11,%rax,8)
    incq %r15
    jmp .loop_faces
    
.hlle_fr_only:
    movq %r15, %rax
    imulq $5, %rax
    movsd -152(%rbp), %xmm0
    movsd %xmm0, (%r11,%rax,8)
    movsd -160(%rbp), %xmm0
    movsd %xmm0, 8(%r11,%rax,8)
    movsd -168(%rbp), %xmm0
    movsd %xmm0, 16(%r11,%rax,8)
    movsd -176(%rbp), %xmm0
    movsd %xmm0, 24(%r11,%rax,8)
    movsd -184(%rbp), %xmm0
    movsd %xmm0, 32(%r11,%rax,8)
    incq %r15
    jmp .loop_faces
    
.use_hllc:
    # F_HLLC calculation
    movsd -32(%rbp), %xmm0          # S_L
    xorpd %xmm13, %xmm13
    ucomisd %xmm13, %xmm0           # S_L >= 0?
    jge .hllc_fl_only
    
    movsd -64(%rbp), %xmm0          # q*
    ucomisd %xmm13, %xmm0           # q* >= 0?
    jge .hllc_left_star
    
    movsd -40(%rbp), %xmm0          # S_R
    ucomisd %xmm13, %xmm0           # S_R >= 0?
    jge .hllc_right_star
    
    # F_HLLC = F_R (S_L < 0, q* < 0, S_R < 0)
    movq %r15, %rax
    imulq $5, %rax
    movsd -152(%rbp), %xmm0
    movsd %xmm0, (%r11,%rax,8)
    movsd -160(%rbp), %xmm0
    movsd %xmm0, 8(%r11,%rax,8)
    movsd -168(%rbp), %xmm0
    movsd %xmm0, 16(%r11,%rax,8)
    movsd -176(%rbp), %xmm0
    movsd %xmm0, 24(%r11,%rax,8)
    movsd -184(%rbp), %xmm0
    movsd %xmm0, 32(%r11,%rax,8)
    incq %r15
    jmp .loop_faces
    
.hllc_fl_only:
    movq %r15, %rax
    imulq $5, %rax
    movsd -112(%rbp), %xmm0
    movsd %xmm0, (%r11,%rax,8)
    movsd -120(%rbp), %xmm0
    movsd %xmm0, 8(%r11,%rax,8)
    movsd -128(%rbp), %xmm0
    movsd %xmm0, 16(%r11,%rax,8)
    movsd -136(%rbp), %xmm0
    movsd %xmm0, 24(%r11,%rax,8)
    movsd -144(%rbp), %xmm0
    movsd %xmm0, 32(%r11,%rax,8)
    incq %r15
    jmp .loop_faces
    
.hllc_left_star:
    # F_HLLC = F_L + S_L (U*_L - U_L)
    movq %r15, %rax
    imulq $5, %rax
    movsd -32(%rbp), %xmm0          # S_L
    
    # v = 0
    movsd -272(%rbp), %xmm1        # U*_L[0]
    subsd -192(%rbp), %xmm1        # U*_L[0] - U_L[0]
    mulsd %xmm0, %xmm1             # S_L * (U*_L[0] - U_L[0])
    addsd -112(%rbp), %xmm1        # F_L[0] + S_L * (U*_L[0] - U_L[0])
    movsd %xmm1, (%r11,%rax,8)
    
    # v = 1
    movsd -280(%rbp), %xmm1        # U*_L[1]
    subsd -200(%rbp), %xmm1        # U*_L[1] - U_L[1]
    mulsd %xmm0, %xmm1             # S_L * (U*_L[1] - U_L[1])
    addsd -120(%rbp), %xmm1        # F_L[1] + ...
    movsd %xmm1, 8(%r11,%rax,8)
    
    # v = 2
    movsd -288(%rbp), %xmm1        # U*_L[2]
    subsd -208(%rbp), %xmm1        # U*_L[2] - U_L[2]
    mulsd %xmm0, %xmm1             # S_L * (U*_L[2] - U_L[2])
    addsd -128(%rbp), %xmm1        # F_L[2] + ...
    movsd %xmm1, 16(%r11,%rax,8)
    
    # v = 3
    movsd -296(%rbp), %xmm1        # U*_L[3]
    subsd -216(%rbp), %xmm1        # U*_L[3] - U_L[3]
    mulsd %xmm0, %xmm1             # S_L * (U*_L[3] - U_L[3])
    addsd -136(%rbp), %xmm1        # F_L[3] + ...
    movsd %xmm1, 24(%r11,%rax,8)
    
    # v = 4
    movsd -304(%rbp), %xmm1        # U*_L[4]
    subsd -224(%rbp), %xmm1        # U*_L[4] - U_L[4]
    mulsd %xmm0, %xmm1             # S_L * (U*_L[4] - U_L[4])
    addsd -144(%rbp), %xmm1        # F_L[4] + ...
    movsd %xmm1, 32(%r11,%rax,8)
    
    incq %r15
    jmp .loop_faces
    
.hllc_right_star:
    # F_HLLC = F_R + S_R (U*_R - U_R)
    movq %r15, %rax
    imulq $5, %rax
    movsd -40(%rbp), %xmm0          # S_R
    
    # v = 0
    movsd -312(%rbp), %xmm1        # U*_R[0]
    subsd -232(%rbp), %xmm1        # U*_R[0] - U_R[0]
    mulsd %xmm0, %xmm1             # S_R * (U*_R[0] - U_R[0])
    addsd -152(%rbp), %xmm1        # F_R[0] + S_R * (U*_R[0] - U_R[0])
    movsd %xmm1, (%r11,%rax,8)
    
    # v = 1
    movsd -320(%rbp), %xmm1        # U*_R[1]
    subsd -240(%rbp), %xmm1        # U*_R[1] - U_R[1]
    mulsd %xmm0, %xmm1             # S_R * (U*_R[1] - U_R[1])
    addsd -160(%rbp), %xmm1        # F_R[1] + ...
    movsd %xmm1, 8(%r11,%rax,8)
    
    # v = 2
    movsd -328(%rbp), %xmm1        # U*_R[2]
    subsd -248(%rbp), %xmm1        # U*_R[2] - U_R[2]
    mulsd %xmm0, %xmm1             # S_R * (U*_R[2] - U_R[2])
    addsd -168(%rbp), %xmm1        # F_R[2] + ...
    movsd %xmm1, 16(%r11,%rax,8)
    
    # v = 3
    movsd -336(%rbp), %xmm1        # U*_R[3]
    subsd -256(%rbp), %xmm1        # U*_R[3] - U_R[3]
    mulsd %xmm0, %xmm1             # S_R * (U*_R[3] - U_R[3])
    addsd -176(%rbp), %xmm1        # F_R[3] + ...
    movsd %xmm1, 24(%r11,%rax,8)
    
    # v = 4
    movsd -344(%rbp), %xmm1        # U*_R[4]
    subsd -264(%rbp), %xmm1        # U*_R[4] - U_R[4]
    mulsd %xmm0, %xmm1             # S_R * (U*_R[4] - U_R[4])
    addsd -184(%rbp), %xmm1        # F_R[4] + ...
    movsd %xmm1, 32(%r11,%rax,8)
    
    incq %r15
    jmp .loop_faces
    
.write_zero_flux:
    movq %r15, %rax
    imulq $5, %rax
    
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r11,%rax,8)
    movsd %xmm0, 8(%r11,%rax,8)
    movsd %xmm0, 16(%r11,%rax,8)
    movsd %xmm0, 24(%r11,%rax,8)
    movsd %xmm0, 32(%r11,%rax,8)
    
    incq %r15
    jmp .loop_faces
    
.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    addq $512, %rsp
    popq %rbp
    retq
