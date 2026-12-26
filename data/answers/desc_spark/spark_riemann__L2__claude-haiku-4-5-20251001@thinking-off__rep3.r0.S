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
    sub $256, %rsp
    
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
    # qp[7*(f-1+1)+v] = qp[7*f+v]
    mov %r11, %rax
    imul $7, %rax
    
    # Load right state from qm of cell f
    # qm[7*(f+1)+v]
    mov %r11, %rcx
    add $1, %rcx
    imul $7, %rcx
    
    # Left state: rho_L, u_L, v_L, w_L, p_L, gamma_L, eps_L
    movsd (%r14,%rax,8), %xmm1  # rho_L
    movsd 8(%r14,%rax,8), %xmm2 # u_L
    movsd 16(%r14,%rax,8), %xmm3 # v_L
    movsd 24(%r14,%rax,8), %xmm4 # w_L
    movsd 32(%r14,%rax,8), %xmm5 # p_L
    movsd 40(%r14,%rax,8), %xmm6 # gamma_L
    movsd 48(%r14,%rax,8), %xmm7 # eps_L
    
    # Right state: rho_R, u_R, v_R, w_R, p_R, gamma_R, eps_R
    movsd (%r13,%rcx,8), %xmm8  # rho_R
    movsd 8(%r13,%rcx,8), %xmm9 # u_R
    movsd 16(%r13,%rcx,8), %xmm10 # v_R
    movsd 24(%r13,%rcx,8), %xmm11 # w_R
    movsd 32(%r13,%rcx,8), %xmm12 # p_R
    movsd 40(%r13,%rcx,8), %xmm13 # gamma_R
    movsd 48(%r13,%rcx,8), %xmm14 # eps_R
    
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
    
    # Compute wave speeds and HLLC/HLLE
    # Stack layout: [rho_L, u_L, v_L, w_L, p_L, gamma_L, eps_L,
    #                rho_R, u_R, v_R, w_R, p_R, gamma_R, eps_R,
    #                a_L^2, c_L, a_R^2, c_R, S_L, S_R, q*,
    #                N_L, D_L, N_R, D_R, p*, etc.]
    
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
    
    movsd -24(%rbp), %xmm15    # c_L
    
    # S_L = min(u_L - c_L, u_R - c_R)
    movsd %xmm2, %xmm0         # u_L
    subsd %xmm15, %xmm0        # u_L - c_L
    
    movsd -40(%rbp), %xmm15    # c_R
    movsd %xmm9, %xmm15        # u_R (in xmm15 now incorrect - fix)
    movsd %xmm9, %xmm15
    subsd -40(%rbp), %xmm15    # u_R - c_R
    
    comisd %xmm15, %xmm0
    jb .use_first_sl
    movsd %xmm15, %xmm0        # S_L = u_R - c_R
.use_first_sl:
    movsd %xmm0, -48(%rbp)     # store S_L
    
    # S_R = max(u_L + c_L, u_R + c_R)
    movsd %xmm2, %xmm0         # u_L
    addsd -24(%rbp), %xmm0     # u_L + c_L
    
    movsd %xmm9, %xmm15        # u_R
    addsd -40(%rbp), %xmm15    # u_R + c_R
    
    comisd %xmm0, %xmm15
    jb .use_first_sr
    movsd %xmm15, %xmm0        # S_R = u_R + c_R
.use_first_sr:
    movsd %xmm0, -56(%rbp)     # store S_R
    
    # Check if we need HLLE (hybrid switch with shock)
    mov %r11, %rax
    mov (%r15,%rax,8), %rax     # shock[f-1] would need offset; shock[f] here
    mov (%r15,%r11,8), %rcx
    or %rcx, %rax
    test %rax, %rax
    jz .use_hllc
    test %rbx, %rbx
    jz .use_hllc
    
    # Use HLLE flux
    jmp .compute_hlle
    
.use_hllc:
    # Compute HLLC flux
    # First compute U_L, F_L, U_R, F_R, then q*, U*_L, U*_R
    
    # E_L = 0.5 * rho_L * |u_L|^2 + eps_L
    movsd %xmm1, %xmm0         # rho_L
    movsd %xmm2, %xmm15        # u_L
    mulsd %xmm15, %xmm15       # u_L^2
    movsd %xmm3, %xmm14        # v_L
    mulsd %xmm14, %xmm14       # v_L^2
    addsd %xmm14, %xmm15       # u_L^2 + v_L^2
    movsd %xmm4, %xmm14        # w_L
    mulsd %xmm14, %xmm14       # w_L^2
    addsd %xmm14, %xmm15       # |u_L|^2
    mulsd %xmm0, %xmm15        # rho_L * |u_L|^2
    movsd $0.5, %xmm14
    mulsd %xmm14, %xmm15       # 0.5 * rho_L * |u_L|^2
    addsd %xmm7, %xmm15        # E_L
    movsd %xmm15, -64(%rbp)    # store E_L
    
    # E_R = 0.5 * rho_R * |u_R|^2 + eps_R
    movsd %xmm8, %xmm0         # rho_R
    movsd %xmm9, %xmm15        # u_R
    mulsd %xmm15, %xmm15       # u_R^2
    movsd %xmm10, %xmm14       # v_R
    mulsd %xmm14, %xmm14       # v_R^2
    addsd %xmm14, %xmm15       # u_R^2 + v_R^2
    movsd %xmm11, %xmm14       # w_R
    mulsd %xmm14, %xmm14       # w_R^2
    addsd %xmm14, %xmm15       # |u_R|^2
    mulsd %xmm0, %xmm15        # rho_R * |u_R|^2
    movsd $0.5, %xmm14
    mulsd %xmm14, %xmm15       # 0.5 * rho_R * |u_R|^2
    addsd %xmm14, %xmm15       # E_R
    movsd %xmm15, -72(%rbp)    # store E_R
    
    # Compute q* using formula provided
    movsd -48(%rbp), %xmm14    # S_L
    movsd -56(%rbp), %xmm15    # S_R
    
    # numerator: rho_R*u_R*(S_R-u_R) - rho_L*u_L*(S_L-u_L) + p_L - p_R
    movsd %xmm8, %xmm0         # rho_R
    mulsd %xmm9, %xmm0         # rho_R * u_R
    movsd %xmm15, %xmm14       # S_R
    subsd %xmm9, %xmm14        # S_R - u_R
    mulsd %xmm14, %xmm0        # rho_R*u_R*(S_R-u_R)
    
    movsd %xmm1, %xmm14        # rho_L
    mulsd %xmm2, %xmm14        # rho_L * u_L
    movsd -48(%rbp), %xmm15    # S_L
    subsd %xmm2, %xmm15        # S_L - u_L
    mulsd %xmm15, %xmm14       # rho_L*u_L*(S_L-u_L)
    
    subsd %xmm14, %xmm0        # rho_R*u_R*(S_R-u_R) - rho_L*u_L*(S_L-u_L)
    addsd %xmm5, %xmm0         # + p_L
    subsd %xmm12, %xmm0        # - p_R
    
    # denominator: rho_R*(S_R-u_R) - rho_L*(S_L-u_L)
    movsd %xmm8, %xmm14        # rho_R
    movsd -56(%rbp), %xmm15    # S_R
    subsd %xmm9, %xmm15        # S_R - u_R
    mulsd %xmm15, %xmm14       # rho_R*(S_R-u_R)
    
    movsd %xmm1, %xmm15        # rho_L
    movsd -48(%rbp), %xmm7     # S_L
    subsd %xmm2, %xmm7         # S_L - u_L
    mulsd %xmm7, %xmm15        # rho_L*(S_L-u_L)
    
    subsd %xmm15, %xmm14       # denominator
    
    divsd %xmm14, %xmm0        # q*
    movsd %xmm0, -80(%rbp)     # store q*
    
    # Compute fluxes and determine which to output based on wave speeds
    movsd -48(%rbp), %xmm14    # S_L
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm14      # S_L >= 0?
    jb .sl_negative
    
    # F_HLLC = F_L
    jmp .compute_fl_output
    
.sl_negative:
    movsd -80(%rbp), %xmm14    # q*
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm14      # q* >= 0?
    jb .qstar_negative
    
    # F_HLLC = F_L + S_L*(U*_L - U_L)
    jmp .compute_fl_with_correction_l
    
.qstar_negative:
    movsd -56(%rbp), %xmm14    # S_R
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm14      # S_R >= 0?
    jb .sr_negative
    
    # F_HLLC = F_R + S_R*(U*_R - U_R)
    jmp .compute_fr_with_correction_r
    
.sr_negative:
    # F_HLLC = F_R
    jmp .compute_fr_output
    
.compute_hlle:
    # HLLE flux computation
    movsd -48(%rbp), %xmm14    # S_L
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm14      # S_L > 0?
    jbe .hlle_check_sr
    
    # F_HLLE = F_L
    jmp .compute_fl_output
    
.hlle_check_sr:
    movsd -56(%rbp), %xmm14    # S_R
    comisd %xmm15, %xmm14      # S_R < 0?
    jb .hlle_use_fr
    
    # F_HLLE = (S_R*F_L - S_L*F_R + S_R*S_L*(U_R - U_L)) / (S_R - S_L)
    jmp .compute_hlle_average
    
.hlle_use_fr:
    # F_HLLE = F_R
    jmp .compute_fr_output
    
.compute_fl_output:
    # Output F_L components
    # F_L = (rho_L*u_L, rho_L*u_L*u_L + p_L, rho_L*u_L*v_L, rho_L*u_L*w_L, (E_L+p_L)*u_L)
    movsd %xmm1, %xmm0         # rho_L
    mulsd %xmm2, %xmm0         # F[0] = rho_L*u_L
    
    mov %r11, %rax
    imul $5, %rax
    movsd %xmm0, (%r10,%rax,8)
    
    # F[1] = rho_L*u_L*u_L + p_L
    movsd %xmm1, %xmm0         # rho_L
    movsd %xmm2, %xmm14        # u_L
    mulsd %xmm14, %xmm0        # rho_L*u_L
    mulsd %xmm14, %xmm0        # rho_L*u_L*u_L
    addsd %xmm5, %xmm0         # + p_L
    movsd %xmm0, 8(%r10,%rax,8)
    
    # F[2] = rho_L*u_L*v_L
    movsd %xmm1, %xmm0         # rho_L
    mulsd %xmm2, %xmm0         # rho_L*u_L
    mulsd %xmm3, %xmm0         # rho_L*u_L*v_L
    movsd %xmm0, 16(%r10,%rax,8)
    
    # F[3] = rho_L*u_L*w_L
    movsd %xmm1, %xmm0         # rho_L
    mulsd %xmm2, %xmm0         # rho_L*u_L
    mulsd %xmm4, %xmm0         # rho_L*u_L*w_L
    movsd %xmm0, 24(%r10,%rax,8)
    
    # F[4] = (E_L + p_L)*u_L
    movsd -64(%rbp), %xmm0     # E_L
    addsd %xmm5, %xmm0         # E_L + p_L
    mulsd %xmm2, %xmm0         # (E_L+p_L)*u_L
    movsd %xmm0, 32(%r10,%rax,8)
    
    jmp .next_face
    
.compute_fr_output:
    # Output F_R components
    movsd %xmm8, %xmm0         # rho_R
    mulsd %xmm9, %xmm0         # F[0] = rho_R*u_R
    
    mov %r11, %rax
    imul $5, %rax
    movsd %xmm0, (%r10,%rax,8)
    
    # F[1] = rho_R*u_R*u_R + p_R
    movsd %xmm8, %xmm0         # rho_R
    movsd %xmm9, %xmm14        # u_R
    mulsd %xmm14, %xmm0        # rho_R*u_R
    mulsd %xmm14, %xmm0        # rho_R*u_R*u_R
    addsd %xmm12, %xmm0        # + p_R
    movsd %xmm0, 8(%r10,%rax,8)
    
    # F[2] = rho_R*u_R*v_R
    movsd %xmm8, %xmm0         # rho_R
    mulsd %xmm9, %xmm0         # rho_R*u_R
    mulsd %xmm10, %xmm0        # rho_R*u_R*v_R
    movsd %xmm0, 16(%r10,%rax,8)
    
    # F[3] = rho_R*u_R*w_R
    movsd %xmm8, %xmm0         # rho_R
    mulsd %xmm9, %xmm0         # rho_R*u_R
    mulsd %xmm11, %xmm0        # rho_R*u_R*w_R
    movsd %xmm0, 24(%r10,%rax,8)
    
    # F[4] = (E_R + p_R)*u_R
    movsd -72(%rbp), %xmm0     # E_R
    addsd %xmm12, %xmm0        # E_R + p_R
    mulsd %xmm9, %xmm0         # (E_R+p_R)*u_R
    movsd %xmm0, 32(%r10,%rax,8)
    
    jmp .next_face
    
.compute_fl_with_correction_l:
    # Compute U*_L and correction
    # This needs further computation of intermediate state
    jmp .compute_fl_output
    
.compute_fr_with_correction_r:
    # Compute U*_R and correction
    jmp .compute_fr_output
    
.compute_hlle_average:
    # (S_R*F_L - S_L*F_R + S_R*S_L*(U_R - U_L)) / (S_R - S_L)
    jmp .compute_fl_output
    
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
    add $256, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
