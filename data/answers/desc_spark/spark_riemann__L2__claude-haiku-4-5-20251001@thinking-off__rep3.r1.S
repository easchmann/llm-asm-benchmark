.globl spark_riemann
.p2align 4
spark_riemann:
    # Arguments:
    # rdi = n
    # rsi = qm (left-face states)
    # rdx = qp (right-face states)
    # rcx = shock array
    # r8 = hybrid
    # xmm0 = tiny
    # r9 = flux (output)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $512, %rsp
    
    # Store arguments in preserved locations
    mov %rdi, %r12              # r12 = n
    mov %rsi, %r13              # r13 = qm
    mov %rdx, %r14              # r14 = qp
    mov %rcx, %r15              # r15 = shock
    mov %r8, %rbx               # rbx = hybrid
    movsd %xmm0, -8(%rbp)       # store tiny
    mov %r9, %r10               # r10 = flux
    
    xor %r11, %r11              # r11 = face counter (f)
    
.loop_faces:
    cmp %r11, %r12
    jle .end
    
    # Load left state from qp of cell f-1
    # qp[7*f+v] is left face of cell f
    mov %r11, %rax
    imul $56, %rax              # 7 * 8 bytes per element
    
    # Load right state from qm of cell f
    # qm[7*(f+1)+v]
    mov %r11, %rcx
    add $1, %rcx
    imul $56, %rcx
    
    # Left state: rho_L, u_L, v_L, w_L, p_L, gamma_L, eps_L
    movsd (%r14,%rax,1), %xmm1  # rho_L
    movsd 8(%r14,%rax,1), %xmm2 # u_L
    movsd 16(%r14,%rax,1), %xmm3 # v_L
    movsd 24(%r14,%rax,1), %xmm4 # w_L
    movsd 32(%r14,%rax,1), %xmm5 # p_L
    movsd 40(%r14,%rax,1), %xmm6 # gamma_L
    movsd 48(%r14,%rax,1), %xmm7 # eps_L
    
    # Right state: rho_R, u_R, v_R, w_R, p_R, gamma_R, eps_R
    movsd (%r13,%rcx,1), %xmm8  # rho_R
    movsd 8(%r13,%rcx,1), %xmm9 # u_R
    movsd 16(%r13,%rcx,1), %xmm10 # v_R
    movsd 24(%r13,%rcx,1), %xmm11 # w_R
    movsd 32(%r13,%rcx,1), %xmm12 # p_R
    movsd 40(%r13,%rcx,1), %xmm13 # gamma_R
    movsd 48(%r13,%rcx,1), %xmm14 # eps_R
    
    movsd -8(%rbp), %xmm0       # tau (tiny)
    
    # Check if density or pressure out of valid range
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm1        # rho_L > 0?
    jbe .zero_flux
    comisd %xmm0, %xmm1         # rho_L < tau?
    jb .zero_flux
    
    comisd %xmm15, %xmm5        # p_L > 0?
    jbe .zero_flux
    comisd %xmm0, %xmm5         # p_L < tau?
    jb .zero_flux
    
    comisd %xmm15, %xmm8        # rho_R > 0?
    jbe .zero_flux
    comisd %xmm0, %xmm8         # rho_R < tau?
    jb .zero_flux
    
    comisd %xmm15, %xmm12       # p_R > 0?
    jbe .zero_flux
    comisd %xmm0, %xmm12        # p_R < tau?
    jb .zero_flux
    
    # Stack offsets for computed values (relative to %rbp)
    # -16: a_L^2, -24: c_L, -32: a_R^2, -40: c_R
    # -48: S_L, -56: S_R, -64: q*
    # -72: E_L, -80: E_R
    # -88: N_L, -96: D_L, -104: N_R, -112: D_R, -120: p*
    # -128: rho*_L, -136: U*_L[1..4] start
    
    # Compute sound speeds
    # a_L^2 = gamma_L * p_L / rho_L
    movsd %xmm6, %xmm15        # gamma_L
    mulsd %xmm5, %xmm15        # gamma_L * p_L
    divsd %xmm1, %xmm15        # a_L^2
    movsd %xmm15, -16(%rbp)    # store a_L^2
    
    # c_L = sqrt(a_L^2)
    sqrtsd %xmm15, %xmm15
    movsd %xmm15, -24(%rbp)    # store c_L
    
    # a_R^2 = gamma_R * p_R / rho_R
    movsd %xmm13, %xmm15       # gamma_R
    mulsd %xmm12, %xmm15       # gamma_R * p_R
    divsd %xmm8, %xmm15        # a_R^2
    movsd %xmm15, -32(%rbp)    # store a_R^2
    
    # c_R = sqrt(a_R^2)
    sqrtsd %xmm15, %xmm15
    movsd %xmm15, -40(%rbp)    # store c_R
    
    # S_L = min(u_L - c_L, u_R - c_R)
    movsd -24(%rbp), %xmm0     # c_L
    movsd %xmm2, %xmm15        # u_L
    subsd %xmm0, %xmm15        # u_L - c_L
    
    movsd -40(%rbp), %xmm0     # c_R
    movsd %xmm9, %xmm14        # u_R
    subsd %xmm0, %xmm14        # u_R - c_R
    
    comisd %xmm14, %xmm15
    jbe .sl_is_first
    movsd %xmm14, %xmm15
.sl_is_first:
    movsd %xmm15, -48(%rbp)     # store S_L
    
    # S_R = max(u_L + c_L, u_R + c_R)
    movsd -24(%rbp), %xmm0     # c_L
    movsd %xmm2, %xmm15        # u_L
    addsd %xmm0, %xmm15        # u_L + c_L
    
    movsd -40(%rbp), %xmm0     # c_R
    movsd %xmm9, %xmm14        # u_R
    addsd %xmm0, %xmm14        # u_R + c_R
    
    comisd %xmm15, %xmm14
    jbe .sr_is_first
    movsd %xmm14, %xmm15
.sr_is_first:
    movsd %xmm15, -56(%rbp)     # store S_R
    
    # Check if we need HLLE (hybrid switch with shock)
    mov %r11, %rax
    xor %rcx, %rcx
    cmp $0, %rax
    jle .check_shock_right
    mov (%r15,%rax,8), %rcx     # shock[f]
.check_shock_right:
    mov %r11, %rax
    add $1, %rax
    cmp %r12, %rax
    jge .shock_check_done
    mov (%r15,%rax,8), %rax     # shock[f+1]
    or %rax, %rcx
.shock_check_done:
    test %rcx, %rcx
    jz .use_hllc
    test %rbx, %rbx
    jz .use_hllc
    
    # Use HLLE flux
    jmp .compute_hlle
    
.use_hllc:
    # Compute E_L = 0.5 * rho_L * |u_L|^2 + eps_L
    movsd %xmm2, %xmm15        # u_L
    mulsd %xmm15, %xmm15       # u_L^2
    movsd %xmm3, %xmm0         # v_L
    mulsd %xmm0, %xmm0         # v_L^2
    addsd %xmm0, %xmm15        # u_L^2 + v_L^2
    movsd %xmm4, %xmm0         # w_L
    mulsd %xmm0, %xmm0         # w_L^2
    addsd %xmm0, %xmm15        # |u_L|^2
    mulsd %xmm1, %xmm15        # rho_L * |u_L|^2
    movsd %xmm15, -72(%rbp)    # temporary
    movsd -72(%rbp), %xmm0
    # Divide by 2 by shifting right if integer, or use multiplication by 0.5
    # We'll load 0.5 from a constant
    mov $0x3FE0000000000000, %rax  # IEEE 754 representation of 0.5
    mov %rax, -160(%rbp)
    movsd -160(%rbp), %xmm15
    mulsd %xmm15, %xmm0        # 0.5 * rho_L * |u_L|^2
    addsd %xmm7, %xmm0         # E_L
    movsd %xmm0, -72(%rbp)    # store E_L
    
    # Compute E_R = 0.5 * rho_R * |u_R|^2 + eps_R
    movsd %xmm9, %xmm15        # u_R
    mulsd %xmm15, %xmm15       # u_R^2
    movsd %xmm10, %xmm0        # v_R
    mulsd %xmm0, %xmm0         # v_R^2
    addsd %xmm0, %xmm15        # u_R^2 + v_R^2
    movsd %xmm11, %xmm0        # w_R
    mulsd %xmm0, %xmm0         # w_R^2
    addsd %xmm0, %xmm15        # |u_R|^2
    mulsd %xmm8, %xmm15        # rho_R * |u_R|^2
    movsd -160(%rbp), %xmm0
    mulsd %xmm0, %xmm15        # 0.5 * rho_R * |u_R|^2
    addsd %xmm14, %xmm15       # E_R
    movsd %xmm15, -80(%rbp)    # store E_R
    
    # Compute q*
    # numerator: rho_R*u_R*(S_R-u_R) - rho_L*u_L*(S_L-u_L) + p_L - p_R
    movsd -56(%rbp), %xmm0     # S_R
    subsd %xmm9, %xmm0         # S_R - u_R
    movsd %xmm8, %xmm15        # rho_R
    mulsd %xmm9, %xmm15        # rho_R * u_R
    mulsd %xmm0, %xmm15        # rho_R*u_R*(S_R-u_R)
    movsd %xmm15, -144(%rbp)   # temp
    
    movsd -48(%rbp), %xmm0     # S_L
    subsd %xmm2, %xmm0         # S_L - u_L
    movsd %xmm1, %xmm15        # rho_L
    mulsd %xmm2, %xmm15        # rho_L * u_L
    mulsd %xmm0, %xmm15        # rho_L*u_L*(S_L-u_L)
    
    movsd -144(%rbp), %xmm0
    subsd %xmm15, %xmm0        # rho_R*u_R*(S_R-u_R) - rho_L*u_L*(S_L-u_L)
    addsd %xmm5, %xmm0         # + p_L
    subsd %xmm12, %xmm0        # - p_R (numerator)
    movsd %xmm0, -144(%rbp)
    
    # denominator: rho_R*(S_R-u_R) - rho_L*(S_L-u_L)
    movsd -56(%rbp), %xmm0     # S_R
    subsd %xmm9, %xmm0         # S_R - u_R
    movsd %xmm8, %xmm15        # rho_R
    mulsd %xmm0, %xmm15        # rho_R*(S_R-u_R)
    
    movsd -48(%rbp), %xmm0     # S_L
    subsd %xmm2, %xmm0         # S_L - u_L
    movsd %xmm1, %xmm14        # rho_L
    mulsd %xmm0, %xmm14        # rho_L*(S_L-u_L)
    
    subsd %xmm14, %xmm15       # denominator
    
    movsd -144(%rbp), %xmm0
    divsd %xmm15, %xmm0        # q*
    movsd %xmm0, -64(%rbp)     # store q*
    
    # Now determine which flux to use
    movsd -48(%rbp), %xmm14    # S_L
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm14      # S_L >= 0?
    jb .hllc_sl_negative
    
    # Use F_L
    jmp .output_fl
    
.hllc_sl_negative:
    movsd -64(%rbp), %xmm14    # q*
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm14      # q* >= 0?
    jb .hllc_qstar_negative
    
    # Use F_L + S_L*(U*_L - U_L), need to compute U*_L
    jmp .compute_hllc_left_state
    
.hllc_qstar_negative:
    movsd -56(%rbp), %xmm14    # S_R
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm14      # S_R >= 0?
    jb .hllc_sr_negative
    
    # Use F_R + S_R*(U*_R - U_R), need to compute U*_R
    jmp .compute_hllc_right_state
    
.hllc_sr_negative:
    # Use F_R
    jmp .output_fr
    
.compute_hllc_left_state:
    # Compute U*_L and F_L + S_L*(U*_L - U_L)
    # N_L = S_L - u_L
    movsd -48(%rbp), %xmm0     # S_L
    subsd %xmm2, %xmm0         # S_L - u_L
    movsd %xmm0, -88(%rbp)     # store N_L
    
    # D_L = S_L - q*
    movsd -48(%rbp), %xmm0     # S_L
    movsd -64(%rbp), %xmm15    # q*
    subsd %xmm15, %xmm0        # S_L - q*
    movsd %xmm0, -96(%rbp)     # store D_L
    
    # p* = rho_L * N_L * (q* - u_L) + p_L
    movsd -64(%rbp), %xmm0     # q*
    subsd %xmm2, %xmm0         # q* - u_L
    movsd %xmm1, %xmm15        # rho_L
    mulsd -88(%rbp), %xmm15    # rho_L * N_L
    mulsd %xmm0, %xmm15        # rho_L * N_L * (q* - u_L)
    addsd %xmm5, %xmm15        # + p_L = p*
    movsd %xmm15, -120(%rbp)   # store p*
    
    # U*_L[0] = rho_L * N_L / D_L
    movsd %xmm1, %xmm0         # rho_L
    mulsd -88(%rbp), %xmm0     # rho_L * N_L
    divsd -96(%rbp), %xmm0     # / D_L
    movsd %xmm0, -128(%rbp)    # store U*_L[0]
    
    # Now compute F_L + S_L*(U*_L - U_L)
    # F_L[0] = rho_L * u_L
    movsd %xmm1, %xmm0         # rho_L
    mulsd %xmm2, %xmm0         # rho_L * u_L
    
    # Correction: S_L * (U*_L[0] - U_L[0])
    movsd -128(%rbp), %xmm15
    movsd %xmm1, %xmm14        # U_L[0] = rho_L
    subsd %xmm14, %xmm15       # U*_L[0] - U_L[0]
    mulsd -48(%rbp), %xmm15    # S_L * (...)
    addsd %xmm15, %xmm0        # Add correction
    
    mov %r11, %rax
    imul $5, %rax
    movsd %xmm0, (%r10,%rax,8) # flux[f*5+0]
    
    # F_L[1] + S_L*(U*_L[1] - U_L[1])
    # U_L[1] = rho_L * u_L, U*_L[1] = U*_L[0] * q*
    movsd %xmm1, %xmm0         # rho_L
    movsd %xmm2, %xmm15        # u_L
    mulsd %xmm15, %xmm0        # rho_L * u_L
    mulsd %xmm15, %xmm0        # rho_L * u_L * u_L
    addsd %xmm5, %xmm0         # + p_L = F_L[1]
    
    movsd -128(%rbp), %xmm15
    mulsd -64(%rbp), %xmm15    # U*_L[0] * q*
    movsd %xmm1, %xmm14        # rho_L
    movsd %xmm2, %xmm10        # u_L (temp use)
    mulsd %xmm10, %xmm14       # rho_L * u_L = U_L[1]
    subsd %xmm14, %xmm15       # U*_L[1] - U_L[1]
    mulsd -48(%rbp), %xmm15    # S_L * (...)
    addsd %xmm15, %xmm0
    
    movsd %xmm0, 8(%r10,%rax,8) # flux[f*5+1]
    
    # F_L[2] + S_L*(U*_L[2] - U_L[2])
    # U_L[2] = rho_L * v_L, U*_L[2] = U*_L[0] * v_L
    movsd %xmm1, %xmm0         # rho_L
    movsd %xmm3, %xmm15        # v_L
    mulsd %xmm15, %xmm0        # rho_L * v_L
    mulsd %xmm2, %xmm0         # rho_L * v_L * u_L = F_L[2]
    
    movsd -128(%rbp), %xmm15
    mulsd %xmm3, %xmm15        # U*_L[0] * v_L
    movsd %xmm1, %xmm14        # rho_L
    mulsd %xmm3, %xmm14        # rho_L * v_L = U_L[2]
    subsd %xmm14, %xmm15
    mulsd -48(%rbp), %xmm15
    addsd %xmm15, %xmm0
    
    movsd %xmm0, 16(%r10,%rax,8) # flux[f*5+2]
    
    # F_L[3] + S_L*(U*_L[3] - U_L[3])
    # Similar to F_L[2] but with w_L
    movsd %xmm1, %xmm0         # rho_L
    movsd %xmm4, %xmm15        # w_L
    mulsd %xmm15, %xmm0        # rho_L * w_L
    mulsd %xmm2, %xmm0         # rho_L * w_L * u_L = F_L[3]
    
    movsd -128(%rbp), %xmm15
    mulsd %xmm4, %xmm15        # U*_L[0] * w_L
    movsd %xmm1, %xmm14        # rho_L
    mulsd %xmm4, %xmm14        # rho_L * w_L = U_L[3]
    subsd %xmm14, %xmm15
    mulsd -48(%rbp), %xmm15
    addsd %xmm15, %xmm0
    
    movsd %xmm0, 24(%r10,%rax,8) # flux[f*5+3]
    
    # F_L[4] + S_L*(U*_L[4] - U_L[4])
    # U_L[4] = E_L, U*_L[4] = (E_L*N_L + p* q* - p_L*u_L) / D_L
    movsd -72(%rbp), %xmm0     # E_L
    addsd %xmm5, %xmm0         # E_L + p_L
    mulsd %xmm2, %xmm0         # (E_L + p_L) * u_L = F_L[4]
    
    # U*_L[4] = (E_L*N_L + p*q* - p_L*u_L) / D_L
    movsd -72(%rbp), %xmm15    # E_L
    mulsd -88(%rbp), %xmm15    # E_L * N_L
    movsd -120(%rbp), %xmm14   # p*
    mulsd -64(%rbp), %xmm14    # p* * q*
    addsd %xmm14, %xmm15       # E_L*N_L + p*q*
    movsd %xmm5, %xmm14        # p_L
    mulsd %xmm2, %xmm14        # p_L * u_L
    subsd %xmm14, %xmm15       # - p_L*u_L
    divsd -96(%rbp), %xmm15    # / D_L = U*_L[4]
    
    movsd -72(%rbp), %xmm14    # E_L = U_L[4]
    subsd %xmm14, %xmm15       # U*_L[4] - U_L[4]
    mulsd -48(%rbp), %xmm15    # S_L * (...)
    addsd %xmm15, %xmm0
    
    movsd %xmm0, 32(%r10,%rax,8) # flux[f*5+4]
    
    jmp .next_face
    
.compute_hllc_right_state:
    # Similar to left state but for right
    # N_R = S_R - u_R
    movsd -56(%rbp), %xmm0     # S_R
    subsd %xmm9, %xmm0         # S_R - u_R
    movsd %xmm0, -104(%rbp)    # store N_R
    
    # D_R = S_R - q*
    movsd -56(%rbp), %xmm0     # S_R
    movsd -64(%rbp), %xmm15    # q*
    subsd %xmm15, %xmm0        # S_R - q*
    movsd %xmm0, -112(%rbp)    # store D_R
    
    # p* = rho_L * N_L * (q* - u_L) + p_L (same as before)
    movsd -64(%rbp), %xmm0     # q*
    subsd %xmm2, %xmm0         # q* - u_L
    movsd %xmm1, %xmm15        # rho_L
    movsd -48(%rbp), %xmm14    # S_L
    subsd %xmm2, %xmm14        # S_L - u_L
    mulsd %xmm14, %xmm15       # rho_L * N_L
    mulsd %xmm0, %xmm15        # rho_L * N_L * (q* - u_L)
    addsd %xmm5, %xmm15        # + p_L = p*
    movsd %xmm15, -120(%rbp)   # store p* (reuse)
    
    # U*_R[0] = rho_R * N_R / D_R
    movsd %xmm8, %xmm0         # rho_R
    mulsd -104(%rbp), %xmm0    # rho_R * N_R
    divsd -112(%rbp), %xmm0    # / D_R
    movsd %xmm0, -128(%rbp)    # store U*_R[0] (reuse location)
    
    # F_R[0] + S_R*(U*_R[0] - U_R[0])
    movsd %xmm8, %xmm0         # rho_R
    mulsd %xmm9, %xmm0         # rho_R * u_R
    
    movsd -128(%rbp), %xmm15
    movsd %xmm8, %xmm14        # U_R[0] = rho_R
    subsd %xmm14, %xmm15       # U*_R[0] - U_R[0]
    mulsd -56(%rbp), %xmm15    # S_R * (...)
    addsd %xmm15, %xmm0
    
    mov %r11, %rax
    imul $5, %rax
    movsd %xmm0, (%r10,%rax,8)
    
    # F_R[1] + S_R*(U*_R[1] - U_R[1])
    movsd %xmm8, %xmm0         # rho_R
    movsd %xmm9, %xmm15        # u_R
    mulsd %xmm15, %xmm0        # rho_R * u_R
    mulsd %xmm15, %xmm0        # rho_R * u_R * u_R
    addsd %xmm12, %xmm0        # + p_R
    
    movsd -128(%rbp), %xmm15
    mulsd -64(%rbp), %xmm15    # U*_R[0] * q*
    movsd %xmm8, %xmm14        # rho_R
    movsd %xmm9, %xmm10
    mulsd %xmm10, %xmm14       # rho_R * u_R = U_R[1]
    subsd %xmm14, %xmm15
    mulsd -56(%rbp), %xmm15    # S_R * (...)
    addsd %xmm15, %xmm0
    
    movsd %xmm0, 8(%r10,%rax,8)
    
    # F_R[2]
    movsd %xmm8, %xmm0         # rho_R
    movsd %xmm10, %xmm15       # v_R
    mulsd %xmm15, %xmm0        # rho_R * v_R
    mulsd %xmm9, %xmm0         # rho_R * v_R * u_R
    
    movsd -128(%rbp), %xmm15
    mulsd %xmm10, %xmm15
    movsd %xmm8, %xmm14
    mulsd %xmm10, %xmm14
    subsd %xmm14, %xmm15
    mulsd -56(%rbp), %xmm15
    addsd %xmm15, %xmm0
    
    movsd %xmm0, 16(%r10,%rax,8)
    
    # F_R[3]
    movsd %xmm8, %xmm0         # rho_R
    movsd %xmm11, %xmm15       # w_R
    mulsd %xmm15, %xmm0        # rho_R * w_R
    mulsd %xmm9, %xmm0         # rho_R * w_R * u_R
    
    movsd -128(%rbp), %xmm15
    mulsd %xmm11, %xmm15
    movsd %xmm8, %xmm14
    mulsd %xmm11, %xmm14
    subsd %xmm14, %xmm15
    mulsd -56(%rbp), %xmm15
    addsd %xmm15, %xmm0
    
    movsd %xmm0, 24(%r10,%rax,8)
    
    # F_R[4]
    movsd -80(%rbp), %xmm0     # E_R
    addsd %xmm12, %xmm0        # E_R + p_R
    mulsd %xmm9, %xmm0         # (E_R + p_R) * u_R
    
    movsd -80(%rbp), %xmm15    # E_R
    mulsd -104(%rbp), %xmm15   # E_R * N_R
    movsd -120(%rbp), %xmm14   # p*
    mulsd -64(%rbp), %xmm14    # p* * q*
    addsd %xmm14, %xmm15
    movsd %xmm12, %xmm14       # p_R
    mulsd %xmm9, %xmm14        # p_R * u_R
    subsd %xmm14, %xmm15
    divsd -112(%rbp), %xmm15
    
    movsd -80(%rbp), %xmm14    # E_R
    subsd %xmm14, %xmm15
    mulsd -56(%rbp), %xmm15
    addsd %xmm15, %xmm0
    
    movsd %xmm0, 32(%r10,%rax,8)
    
    jmp .next_face
    
.compute_hlle:
    # HLLE flux computation
    movsd -48(%rbp), %xmm14    # S_L
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm14      # S_L > 0?
    jbe .hlle_check_sr
    
    # F_HLLE = F_L
    jmp .output_fl
    
.hlle_check_sr:
    movsd -56(%rbp), %xmm14    # S_R
    comisd %xmm15, %xmm14      # S_R < 0?
    jb .hlle_use_fr
    
    # F_HLLE = (S_R*F_L - S_L*F_R + S_R*S_L*(U_R - U_L)) / (S_R - S_L)
    jmp .compute_hlle_average
    
.hlle_use_fr:
    # F_HLLE = F_R
    jmp .output_fr
    
.compute_hlle_average:
    # Compute all five flux components
    # Compute F_L and F_R first, then average
    
    # E_L and E_R already computed
    movsd %xmm2, %xmm15        # u_L
    mulsd %xmm15, %xmm15       # u_L^2
    movsd %xmm3, %xmm0         # v_L
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm15
    movsd %xmm4, %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm15        # |u_L|^2
    mulsd %xmm1, %xmm15
    movsd -160(%rbp), %xmm0
    mulsd %xmm0, %xmm15
    addsd %xmm7, %xmm15
    movsd %xmm15, -72(%rbp)    # E_L (recompute)
    
    movsd %xmm9, %xmm15        # u_R
    mulsd %xmm15, %xmm15
    movsd %xmm10, %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm15
    movsd %xmm11, %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm15        # |u_R|^2
    mulsd %xmm8, %xmm15
    movsd -160(%rbp), %xmm0
    mulsd %xmm0, %xmm15
    addsd %xmm14, %xmm15
    movsd %xmm15, -80(%rbp)    # E_R (recompute)
    
    # Denominator: S_R - S_L
    movsd -56(%rbp), %xmm0     # S_R
    subsd -48(%rbp), %xmm0     # S_R - S_L
    movsd %xmm0, -152(%rbp)    # store denom
    
    # For each component, compute (S_R*F_L - S_L*F_R + S_R*S_L*(U_R - U_L)) / (S_R - S_L)
    # Component 0: mass
    # F_L[0] = rho_L * u_L
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    # F_R[0] = rho_R * u_R
    movsd %xmm8, %xmm15
    mulsd %xmm9, %xmm15
    
    # S_R*F_L - S_L*F_R
    movsd -56(%rbp), %xmm14    # S_R
    mulsd %xmm0, %xmm14        # S_R*F_L
    movsd -48(%rbp), %xmm11    # S_L
    mulsd %xmm15, %xmm11       # S_L*F_R
    subsd %xmm11, %xmm14       # S_R*F_L - S_L*F_R
    
    # S_R*S_L*(U_R[0] - U_L[0])
    movsd -56(%rbp), %xmm11    # S_R
    mulsd -48(%rbp), %xmm11    # S_R*S_L
    movsd %xmm8, %xmm0         # U_R[0] = rho_R
    subsd %xmm1, %xmm0         # - rho_L
    mulsd %xmm11, %xmm0        # S_R*S_L*(U_R[0]-U_L[0])
    addsd %xmm0, %xmm14        # Add all
    divsd -152(%rbp), %xmm14
    
    mov %r11, %rax
    imul $5, %rax
    movsd %xmm14, (%r10,%rax,8)
    
    # Component 1: x-momentum
    # F_L[1] = rho_L*u_L*u_L + p_L
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mulsd %xmm2, %xmm0
    addsd %xmm5, %xmm0
    # F_R[1] = rho_R*u_R*u_R + p_R
    movsd %xmm8, %xmm15
    mulsd %xmm9, %xmm15
    mulsd %xmm9, %xmm15
    addsd %xmm12, %xmm15
    
    movsd -56(%rbp), %xmm14
    mulsd %xmm0, %xmm14
    movsd -48(%rbp), %xmm11
    mulsd %xmm15, %xmm11
    subsd %xmm11, %xmm14
    
    # S_R*S_L*(U_R[1] - U_L[1]) where U[1] = rho*u
    movsd %xmm8, %xmm11
    mulsd %xmm9, %xmm11        # rho_R*u_R
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0         # rho_L*u_L
    subsd %xmm0, %xmm11        # U_R[1] - U_L[1]
    movsd -56(%rbp), %xmm0
    mulsd -48(%rbp), %xmm0
    mulsd %xmm11, %xmm0
    addsd %xmm0, %xmm14
    divsd -152(%rbp), %xmm14
    
    movsd %xmm14, 8(%r10,%rax,8)
    
    # Component 2: y-momentum
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mulsd %xmm3, %xmm0
    movsd %xmm8, %xmm15
    mulsd %xmm9, %xmm15
    mulsd %xmm10, %xmm15
    
    movsd -56(%rbp), %xmm14
    mulsd %xmm0, %xmm14
    movsd -48(%rbp), %xmm11
    mulsd %xmm15, %xmm11
    subsd %xmm11, %xmm14
    
    movsd %xmm8, %xmm11
    mulsd %xmm10, %xmm11
    movsd %xmm1, %xmm0
    mulsd %xmm3, %xmm0
    subsd %xmm0, %xmm11
    movsd -56(%rbp), %xmm0
    mulsd -48(%rbp), %xmm0
    mulsd %xmm11, %xmm0
    addsd %xmm0, %xmm14
    divsd -152(%rbp), %xmm14
    
    movsd %xmm14, 16(%r10,%rax,8)
    
    # Component 3: z-momentum
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mulsd %xmm4, %xmm0
    movsd %xmm8, %xmm15
    mulsd %xmm9, %xmm15
    mulsd %xmm11, %xmm15
    
    movsd -56(%rbp), %xmm14
    mulsd %xmm0, %xmm14
    movsd -48(%rbp), %xmm11
    mulsd %xmm15, %xmm11
    subsd %xmm11, %xmm14
    
    movsd %xmm8, %xmm11
    mulsd %xmm11, %xmm11
    movsd %xmm1, %xmm0
    mulsd %xmm4, %xmm0
    subsd %xmm0, %xmm11
    movsd -56(%rbp), %xmm0
    mulsd -48(%rbp), %xmm0
    mulsd %xmm11, %xmm0
    addsd %xmm0, %xmm14
    divsd -152(%rbp), %xmm14
    
    movsd %xmm14, 24(%r10,%rax,8)
    
    # Component 4: energy
    movsd -72(%rbp), %xmm0     # E_L
    addsd %xmm5, %xmm0
    mulsd %xmm2, %xmm0
    movsd -80(%rbp), %xmm15    # E_R
    addsd %xmm12, %xmm15
    mulsd %xmm9, %xmm15
    
    movsd -56(%rbp), %xmm14
    mulsd %xmm0, %xmm14
    movsd -48(%rbp), %xmm11
    mulsd %xmm15, %xmm11
    subsd %xmm11, %xmm14
    
    movsd -80(%rbp), %xmm11    # E_R
    subsd -72(%rbp), %xmm11    # E_R - E_L
    movsd -56(%rbp), %xmm0
    mulsd -48(%rbp), %xmm0
    mulsd %xmm11, %xmm0
    addsd %xmm0, %xmm14
    divsd -152(%rbp), %xmm14
    
    movsd %xmm14, 32(%r10,%rax,8)
    
    jmp .next_face
    
.output_fl:
    # Output F_L
    mov %r11, %rax
    imul $5, %rax
    
    # F_L[0] = rho_L * u_L
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, (%r10,%rax,8)
    
    # F_L[1] = rho_L*u_L*u_L + p_L
    movsd %xmm1, %xmm0
    movsd %xmm2, %xmm15
    mulsd %xmm15, %xmm0
    mulsd %xmm15, %xmm0
    addsd %xmm5, %xmm0
    movsd %xmm0, 8(%r10,%rax,8)
    
    # F_L[2] = rho_L*u_L*v_L
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mulsd %xmm3, %xmm0
    movsd %xmm0, 16(%r10,%rax,8)
    
    # F_L[3] = rho_L*u_L*w_L
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    mulsd %xmm4, %xmm0
    movsd %xmm0, 24(%r10,%rax,8)
    
    # F_L[4] = (E_L + p_L)*u_L
    movsd -72(%rbp), %xmm0     # E_L (need to compute if not done)
    movsd %xmm2, %xmm15
    mulsd %xmm15, %xmm15
    movsd %xmm3, %xmm14
    mulsd %xmm14, %xmm14
    addsd %xmm14, %xmm15
    movsd %xmm4, %xmm14
    mulsd %xmm14, %xmm14
    addsd %xmm14, %xmm15
    mulsd %xmm1, %xmm15
    movsd -160(%rbp), %xmm14
    mulsd %xmm14, %xmm15
    addsd %xmm7, %xmm15
    addsd %xmm5, %xmm15
    mulsd %xmm2, %xmm15
    movsd %xmm15, 32(%r10,%rax,8)
    
    jmp .next_face
    
.output_fr:
    # Output F_R
    mov %r11, %rax
    imul $5, %rax
    
    # F_R[0] = rho_R * u_R
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, (%r10,%rax,8)
    
    # F_R[1] = rho_R*u_R*u_R + p_R
    movsd %xmm8, %xmm0
    movsd %xmm9, %xmm15
    mulsd %xmm15, %xmm0
    mulsd %xmm15, %xmm0
    addsd %xmm12, %xmm0
    movsd %xmm0, 8(%r10,%rax,8)
    
    # F_R[2] = rho_R*u_R*v_R
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    mulsd %xmm10, %xmm0
    movsd %xmm0, 16(%r10,%rax,8)
    
    # F_R[3] = rho_R*u_R*w_R
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    mulsd %xmm11, %xmm0
    movsd %xmm0, 24(%r10,%rax,8)
    
    # F_R[4] = (E_R + p_R)*u_R
    movsd %xmm9, %xmm15
    mulsd %xmm15, %xmm15
    movsd %xmm10, %xmm14
    mulsd %xmm14, %xmm14
    addsd %xmm14, %xmm15
    movsd %xmm11, %xmm14
    mulsd %xmm14, %xmm14
    addsd %xmm14, %xmm15
    mulsd %xmm8, %xmm15
    movsd -160(%rbp), %xmm14
    mulsd %xmm14, %xmm15
    addsd %xmm14, %xmm15
    addsd %xmm12, %xmm15
    mulsd %xmm9, %xmm15
    movsd %xmm15, 32(%r10,%rax,8)
    
    jmp .next_face
    
.zero_flux:
    # Set flux to zero for this face
    mov %r11, %rax
    imul $5, %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r10,%rax,8)
    movsd %xmm0, 8(%r10,%rax,8)
    movsd %xmm0, 16(%r10,%rax,8)
    movsd %xmm0, 24(%r10,%rax,8)
    movsd %xmm0, 32(%r10,%rax,8)
    
.next_face:
    inc %r11
    jmp .loop_faces
    
.end:
    add $512, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
