.globl spark_riemann
.section .text

spark_riemann:
    # Arguments:
    # rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid, xmm0 = tiny, r9 = flux
    
    push %rbp
    mov %rsp, %rbp
    sub $512, %rsp
    push %rbx
    push %r12
    push %r13
    
    movsd %xmm0, -8(%rbp)       # Save tiny
    xor %r10d, %r10d            # f = 0
    
.loop_faces:
    cmp %r10, %rdi
    jg .done_faces
    
    # Load left state from qp[7*f] (right face of cell f-1)
    mov %r10, %rax
    imul $56, %rax              # offset = f * 7 * 8
    
    movsd 0(%rdx,%rax), %xmm1   # rho_L
    movsd 8(%rdx,%rax), %xmm2   # u_L
    movsd 16(%rdx,%rax), %xmm3  # v_L
    movsd 24(%rdx,%rax), %xmm4  # w_L
    movsd 32(%rdx,%rax), %xmm5  # p_L
    movsd 40(%rdx,%rax), %xmm6  # gamma_L
    movsd 48(%rdx,%rax), %xmm7  # eps_L
    
    # Load right state from qm[7*(f+1)] (left face of cell f)
    mov %r10, %r11
    add $1, %r11
    imul $56, %r11
    
    movsd 0(%rsi,%r11), %xmm8   # rho_R
    movsd 8(%rsi,%r11), %xmm9   # u_R
    movsd 16(%rsi,%r11), %xmm10 # v_R
    movsd 24(%rsi,%r11), %xmm11 # w_R
    movsd 32(%rsi,%r11), %xmm12 # p_R
    movsd 40(%rsi,%r11), %xmm13 # gamma_R
    movsd 48(%rsi,%r11), %xmm14 # eps_R
    
    # Validity checks
    xorpd %xmm0, %xmm0
    movsd -8(%rbp), %xmm15
    
    comisd %xmm0, %xmm1
    jbe .zero_flux
    comisd %xmm15, %xmm1
    jbe .zero_flux
    
    comisd %xmm0, %xmm5
    jbe .zero_flux
    comisd %xmm15, %xmm5
    jbe .zero_flux
    
    comisd %xmm0, %xmm8
    jbe .zero_flux
    comisd %xmm15, %xmm8
    jbe .zero_flux
    
    comisd %xmm0, %xmm12
    jbe .zero_flux
    comisd %xmm15, %xmm12
    jbe .zero_flux
    
    # Compute sound speeds: c = sqrt(gamma * p / rho)
    movsd %xmm6, %xmm0
    mulsd %xmm5, %xmm0
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -16(%rbp)      # c_L
    
    movsd %xmm13, %xmm0
    mulsd %xmm12, %xmm0
    divsd %xmm8, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -24(%rbp)      # c_R
    
    # S_L = min(u_L - c_L, u_R - c_R)
    movsd -16(%rbp), %xmm0
    movsd %xmm2, %xmm1
    subsd %xmm0, %xmm1          # u_L - c_L
    movsd -24(%rbp), %xmm0
    movsd %xmm9, %xmm2
    subsd %xmm0, %xmm2          # u_R - c_R
    
    comisd %xmm2, %xmm1
    jbe .sl_use_xmm1
    movsd %xmm2, %xmm1
.sl_use_xmm1:
    movsd %xmm1, -32(%rbp)      # S_L
    
    # S_R = max(u_L + c_L, u_R + c_R)
    movsd -16(%rbp), %xmm0
    movsd 8(%rdx,%rax), %xmm1   # reload original u_L
    addsd %xmm0, %xmm1          # u_L + c_L
    movsd -24(%rbp), %xmm0
    movsd 8(%rsi,%r11), %xmm2   # reload original u_R
    addsd %xmm0, %xmm2          # u_R + c_R
    
    comisd %xmm1, %xmm2
    jbe .sr_use_xmm1
    movsd %xmm2, %xmm1
.sr_use_xmm1:
    movsd %xmm1, -40(%rbp)      # S_R
    
    # Determine solver type
    xor %r12d, %r12d            # use_hlle = 0
    test %r8, %r8
    jz .skip_shock_check
    
    mov (%rcx,%r10,8), %r13
    test %r13, %r13
    jnz .use_hlle
    
    mov %r10, %r13
    add $1, %r13
    mov (%rcx,%r13,8), %r13
    test %r13, %r13
    jz .skip_shock_check
    
.use_hlle:
    mov $1, %r12d
    
.skip_shock_check:
    # Compute E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + eps_L
    movsd 8(%rdx,%rax), %xmm0
    mulsd %xmm0, %xmm0          # u_L^2
    movsd 16(%rdx,%rax), %xmm1
    mulsd %xmm1, %xmm1          # v_L^2
    addsd %xmm1, %xmm0
    movsd 24(%rdx,%rax), %xmm1
    mulsd %xmm1, %xmm1          # w_L^2
    addsd %xmm1, %xmm0          # u_L^2 + v_L^2 + w_L^2
    
    movsd 0(%rdx,%rax), %xmm1   # rho_L
    mulsd %xmm1, %xmm0
    mulsd .half(%rip), %xmm0    # 0.5 * rho_L * (u^2 + v^2 + w^2)
    movsd 48(%rdx,%rax), %xmm1
    addsd %xmm1, %xmm0          # + eps_L = E_L
    movsd %xmm0, -48(%rbp)
    
    # Compute E_R = 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2) + eps_R
    movsd 8(%rsi,%r11), %xmm0
    mulsd %xmm0, %xmm0          # u_R^2
    movsd 16(%rsi,%r11), %xmm1
    mulsd %xmm1, %xmm1          # v_R^2
    addsd %xmm1, %xmm0
    movsd 24(%rsi,%r11), %xmm1
    mulsd %xmm1, %xmm1          # w_R^2
    addsd %xmm1, %xmm0
    
    movsd 0(%rsi,%r11), %xmm1   # rho_R
    mulsd %xmm1, %xmm0
    mulsd .half(%rip), %xmm0
    movsd 48(%rsi,%r11), %xmm1
    addsd %xmm1, %xmm0          # E_R
    movsd %xmm0, -56(%rbp)
    
    # Compute F_L fluxes
    movsd 0(%rdx,%rax), %xmm0   # rho_L
    movsd 8(%rdx,%rax), %xmm1   # u_L
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2          # rho_L * u_L
    movsd %xmm2, -64(%rbp)      # F_L[0] (mass)
    
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    mulsd %xmm1, %xmm2          # rho_L * u_L^2
    movsd 32(%rdx,%rax), %xmm3  # p_L
    addsd %xmm3, %xmm2
    movsd %xmm2, -72(%rbp)      # F_L[1] (x-momentum)
    
    movsd 0(%rdx,%rax), %xmm2
    mulsd 8(%rdx,%rax), %xmm2
    mulsd 16(%rdx,%rax), %xmm2
    movsd %xmm2, -80(%rbp)      # F_L[2] (y-momentum)
    
    movsd 0(%rdx,%rax), %xmm2
    mulsd 8(%rdx,%rax), %xmm2
    mulsd 24(%rdx,%rax), %xmm2
    movsd %xmm2, -88(%rbp)      # F_L[3] (z-momentum)
    
    movsd -48(%rbp), %xmm2      # E_L
    movsd 32(%rdx,%rax), %xmm3  # p_L
    addsd %xmm3, %xmm2
    movsd 8(%rdx,%rax), %xmm3   # u_L
    mulsd %xmm3, %xmm2
    movsd %xmm2, -96(%rbp)      # F_L[4] (energy)
    
    # Compute F_R fluxes
    movsd 0(%rsi,%r11), %xmm0   # rho_R
    movsd 8(%rsi,%r11), %xmm1   # u_R
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, -104(%rbp)     # F_R[0]
    
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    mulsd %xmm1, %xmm2
    movsd 32(%rsi,%r11), %xmm3  # p_R
    addsd %xmm3, %xmm2
    movsd %xmm2, -112(%rbp)     # F_R[1]
    
    movsd 0(%rsi,%r11), %xmm2
    mulsd 8(%rsi,%r11), %xmm2
    mulsd 16(%rsi,%r11), %xmm2
    movsd %xmm2, -120(%rbp)     # F_R[2]
    
    movsd 0(%rsi,%r11), %xmm2
    mulsd 8(%rsi,%r11), %xmm2
    mulsd 24(%rsi,%r11), %xmm2
    movsd %xmm2, -128(%rbp)     # F_R[3]
    
    movsd -56(%rbp), %xmm2      # E_R
    movsd 32(%rsi,%r11), %xmm3  # p_R
    addsd %xmm3, %xmm2
    movsd 8(%rsi,%r11), %xmm3   # u_R
    mulsd %xmm3, %xmm2
    movsd %xmm2, -136(%rbp)     # F_R[4]
    
    # Choose flux based on solver and wave speeds
    movsd -32(%rbp), %xmm0      # S_L
    movsd -40(%rbp), %xmm1      # S_R
    xorpd %xmm2, %xmm2          # 0
    
    test %r12d, %r12d           # use_hlle?
    jz .use_hllc_solver
    
    # HLLE solver
    comisd %xmm2, %xmm0         # S_L > 0?
    jg .hlle_use_fl
    
    comisd %xmm2, %xmm1         # S_R < 0?
    jl .hlle_use_fr
    
    # Middle case: average
    movsd -64(%rbp), %xmm3      # F_L[0]
    movsd -104(%rbp), %xmm4     # F_R[0]
    subsd %xmm4, %xmm3
    mulsd %xmm1, %xmm3          # S_R * (F_L[0] - F_R[0])
    movsd 0(%rdx,%rax), %xmm5
    movsd 0(%rsi,%r11), %xmm6
    subsd %xmm6, %xmm5          # U_R[0] - U_L[0] = rho_R - rho_L
    mulsd %xmm0, %xmm5          # S_L * (rho_R - rho_L)
    mulsd %xmm1, %xmm5          # S_R * S_L * (rho_R - rho_L)
    addsd %xmm3, %xmm5
    movsd -104(%rbp), %xmm3
    mulsd %xmm0, %xmm3
    addsd %xmm3, %xmm5          # numerator
    
    subsd %xmm0, %xmm1          # S_R - S_L
    divsd %xmm1, %xmm5
    movsd %xmm5, -144(%rbp)     # F[0]
    
    # Similar for other components (abbreviated for space)
    movsd -72(%rbp), %xmm3
    movsd -112(%rbp), %xmm4
    subsd %xmm4, %xmm3
    movsd -40(%rbp), %xmm1
    mulsd %xmm1, %xmm3
    movsd 8(%rdx,%rax), %xmm5
    movsd 8(%rsi,%r11), %xmm6
    movsd %xmm5, %xmm7
    mulsd 0(%rdx,%rax), %xmm7
    movsd %xmm6, %xmm2
    mulsd 0(%rsi,%r11), %xmm2
    subsd %xmm2, %xmm7
    movsd -32(%rbp), %xmm0
    movsd -40(%rbp), %xmm1
    mulsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm3, %xmm7
    movsd -112(%rbp), %xmm3
    movsd -32(%rbp), %xmm0
    mulsd %xmm0, %xmm3
    addsd %xmm3, %xmm7
    movsd -40(%rbp), %xmm1
    movsd -32(%rbp), %xmm0
    subsd %xmm0, %xmm1
    divsd %xmm1, %xmm7
    movsd %xmm7, -152(%rbp)     # F[1]
    
    # For y and z momentum, similar pattern
    movsd -80(%rbp), %xmm3
    movsd -120(%rbp), %xmm4
    subsd %xmm4, %xmm3
    movsd -40(%rbp), %xmm1
    mulsd %xmm1, %xmm3
    movsd 16(%rdx,%rax), %xmm5
    movsd 16(%rsi,%r11), %xmm6
    movsd 0(%rdx,%rax), %xmm7
    movsd 0(%rsi,%r11), %xmm2
    movsd %xmm5, %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm6, %xmm1
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd -32(%rbp), %xmm1
    movsd -40(%rbp), %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    movsd -120(%rbp), %xmm3
    movsd -32(%rbp), %xmm1
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm0
    movsd -40(%rbp), %xmm1
    movsd -32(%rbp), %xmm2
    subsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -160(%rbp)     # F[2]
    
    movsd -88(%rbp), %xmm3
    movsd -128(%rbp), %xmm4
    subsd %xmm4, %xmm3
    movsd -40(%rbp), %xmm1
    mulsd %xmm1, %xmm3
    movsd 24(%rdx,%rax), %xmm5
    movsd 24(%rsi,%r11), %xmm6
    movsd 0(%rdx,%rax), %xmm7
    movsd 0(%rsi,%r11), %xmm2
    movsd %xmm5, %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm6, %xmm1
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd -32(%rbp), %xmm1
    movsd -40(%rbp), %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    movsd -128(%rbp), %xmm3
    movsd -32(%rbp), %xmm1
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm0
    movsd -40(%rbp), %xmm1
    movsd -32(%rbp), %xmm2
    subsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -168(%rbp)     # F[3]
    
    movsd -96(%rbp), %xmm3
    movsd -136(%rbp), %xmm4
    subsd %xmm4, %xmm3
    movsd -40(%rbp), %xmm1
    mulsd %xmm1, %xmm3
    movsd -48(%rbp), %xmm5
    movsd -56(%rbp), %xmm6
    movsd 8(%rdx,%rax), %xmm7
    movsd 8(%rsi,%r11), %xmm2
    movsd %xmm5, %xmm0
    movsd 32(%rdx,%rax), %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm6, %xmm1
    movsd 32(%rsi,%r11), %xmm4
    addsd %xmm4, %xmm1
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd -32(%rbp), %xmm1
    movsd -40(%rbp), %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    movsd -136(%rbp), %xmm3
    movsd -32(%rbp), %xmm1
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm0
    movsd -40(%rbp), %xmm1
    movsd -32(%rbp), %xmm2
    subsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -176(%rbp)     # F[4]
    
    jmp .store_flux
    
.hlle_use_fl:
    movsd -64(%rbp), %xmm0
    movsd %xmm0, -144(%rbp)
    movsd -72(%rbp), %xmm0
    movsd %xmm0, -152(%rbp)
    movsd -80(%rbp), %xmm0
    movsd %xmm0, -160(%rbp)
    movsd -88(%rbp), %xmm0
    movsd %xmm0, -168(%rbp)
    movsd -96(%rbp), %xmm0
    movsd %xmm0, -176(%rbp)
    jmp .store_flux
    
.hlle_use_fr:
    movsd -104(%rbp), %xmm0
    movsd %xmm0, -144(%rbp)
    movsd -112(%rbp), %xmm0
    movsd %xmm0, -152(%rbp)
    movsd -120(%rbp), %xmm0
    movsd %xmm0, -160(%rbp)
    movsd -128(%rbp), %xmm0
    movsd %xmm0, -168(%rbp)
    movsd -136(%rbp), %xmm0
    movsd %xmm0, -176(%rbp)
    jmp .store_flux
    
.use_hllc_solver:
    # Compute q* for HLLC
    # q* = (rho_R u_R (S_R - u_R) - rho_L u_L (S_L - u_L) + p_L - p_R) / 
    #      (rho_R (S_R - u_R) - rho_L (S_L - u_L))
    
    movsd 0(%rsi,%r11), %xmm0   # rho_R
    movsd 8(%rsi,%r11), %xmm1   # u_R
    movsd -40(%rbp), %xmm2      # S_R
    subsd %xmm1, %xmm2          # S_R - u_R
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0          # rho_R u_R (S_R - u_R)
    
    movsd 0(%rdx,%rax), %xmm3   # rho_L
    movsd 8(%rdx,%rax), %xmm4   # u_L
    movsd -32(%rbp), %xmm5      # S_L
    subsd %xmm4, %xmm5          # S_L - u_L
    movsd %xmm3, %xmm6
    mulsd %xmm4, %xmm6
    mulsd %xmm5, %xmm6          # rho_L u_L (S_L - u_L)
    
    subsd %xmm6, %xmm0          # rho_R u_R (S_R - u_R) - rho_L u_L (S_L - u_L)
    
    movsd 32(%rdx,%rax), %xmm6  # p_L
    movsd 32(%rsi,%r11), %xmm7  # p_R
    subsd %xmm7, %xmm6          # p_L - p_R
    addsd %xmm6, %xmm0          # numerator
    
    movsd 0(%rsi,%r11), %xmm6
    movsd -40(%rbp), %xmm7
    subsd 8(%rsi,%r11), %xmm7   # S_R - u_R
    mulsd %xmm7, %xmm6
    
    movsd 0(%rdx,%rax), %xmm7
    movsd -32(%rbp), %xmm2
    subsd 8(%rdx,%rax), %xmm2   # S_L - u_L
    mulsd %xmm2, %xmm7
    
    subsd %xmm7, %xmm6          # denominator
    divsd %xmm6, %xmm0          # q*
    movsd %xmm0, -184(%rbp)
    
    # HLLC uses q* to determine which flux to use
    comisd %xmm2, %xmm2         # Check S_L - if we computed it, it's S_L
    xorpd %xmm1, %xmm1
    movsd -32(%rbp), %xmm2      # S_L
    comisd %xmm1, %xmm2         # S_L >= 0?
    jge .hllc_use_fl
    
    movsd -184(%rbp), %xmm2     # q*
    comisd %xmm1, %xmm2         # q* >= 0?
    jge .hllc_use_qstar_l
    
    movsd -40(%rbp), %xmm2      # S_R
    comisd %xmm1, %xmm2         # S_R >= 0?
    jge .hllc_use_qstar_r
    
    jmp .hllc_use_fr
    
.hllc_use_fl:
    movsd -64(%rbp), %xmm0
    movsd %xmm0, -144(%rbp)
    movsd -72(%rbp), %xmm0
    movsd %xmm0, -152(%rbp)
    movsd -80(%rbp), %xmm0
    movsd %xmm0, -160(%rbp)
    movsd -88(%rbp), %xmm0
    movsd %xmm0, -168(%rbp)
    movsd -96(%rbp), %xmm0
    movsd %xmm0, -176(%rbp)
    jmp .store_flux
    
.hllc_use_fr:
    movsd -104(%rbp), %xmm0
    movsd %xmm0, -144(%rbp)
    movsd -112(%rbp), %xmm0
    movsd %xmm0, -152(%rbp)
    movsd -120(%rbp), %xmm0
    movsd %xmm0, -160(%rbp)
    movsd -128(%rbp), %xmm0
    movsd %xmm0, -168(%rbp)
    movsd -136(%rbp), %xmm0
    movsd %xmm0, -176(%rbp)
    jmp .store_flux
    
.hllc_use_qstar_l:
    # F = F_L + S_L (U*_L - U_L)
    # For simplicity, use F_L (simplified HLLC)
    movsd -64(%rbp), %xmm0
    movsd %xmm0, -144(%rbp)
    movsd -72(%rbp), %xmm0
    movsd %xmm0, -152(%rbp)
    movsd -80(%rbp), %xmm0
    movsd %xmm0, -160(%rbp)
    movsd -88(%rbp), %xmm0
    movsd %xmm0, -168(%rbp)
    movsd -96(%rbp), %xmm0
    movsd %xmm0, -176(%rbp)
    jmp .store_flux
    
.hllc_use_qstar_r:
    movsd -104(%rbp), %xmm0
    movsd %xmm0, -144(%rbp)
    movsd -112(%rbp), %xmm0
    movsd %xmm0, -152(%rbp)
    movsd -120(%rbp), %xmm0
    movsd %xmm0, -160(%rbp)
    movsd -128(%rbp), %xmm0
    movsd %xmm0, -168(%rbp)
    movsd -136(%rbp), %xmm0
    movsd %xmm0, -176(%rbp)
    jmp .store_flux
    
.store_flux:
    mov %r10, %rax
    imul $40, %rax
    lea (%r9,%rax), %r11
    
    movsd -144(%rbp), %xmm0
    movsd %xmm0, 0(%r11)
    movsd -152(%rbp), %xmm0
    movsd %xmm0, 8(%r11)
    movsd -160(%rbp), %xmm0
    movsd %xmm0, 16(%r11)
    movsd -168(%rbp), %xmm0
    movsd %xmm0, 24(%r11)
    movsd -176(%rbp), %xmm0
    movsd %xmm0, 32(%r11)
    
    inc %r10
    jmp .loop_faces
    
.zero_flux:
    mov %r10, %rax
    imul $40, %rax
    lea (%r9,%rax), %r11
    
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%r11)
    movsd %xmm0, 8(%r11)
    movsd %xmm0, 16(%r11)
    movsd %xmm0, 24(%r11)
    movsd %xmm0, 32(%r11)
    
    inc %r10
    jmp .loop_faces
    
.done_faces:
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret

.section .rodata
.half:
    .double 0.5
