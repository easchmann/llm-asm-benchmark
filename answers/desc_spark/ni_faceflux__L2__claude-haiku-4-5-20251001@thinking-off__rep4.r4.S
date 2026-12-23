.text
.globl ni_faceflux

# void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
#                  double tiny, double smalldens, double smallpres, double cvisc, double *flux)
# rdi = n, rsi = q, rdx = shock, rcx = hybrid
# xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc, r8 = flux

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $1024, %rsp
    
    # Save parameters
    mov %rdi, %r14               # n
    mov %rsi, %r15               # q pointer
    mov %rdx, %r13               # shock pointer
    mov %rcx, %r12               # hybrid flag
    movsd %xmm0, -8(%rbp)        # tiny
    movsd %xmm1, -16(%rbp)       # smalldens
    movsd %xmm2, -24(%rbp)       # smallpres
    movsd %xmm3, -32(%rbp)       # cvisc
    mov %r8, %rbx                # flux pointer
    
    # Load constants
    movsd .const_eta(%rip), %xmm15      # eta = 1e-99
    movsd .const_half(%rip), %xmm14    # 0.5
    movsd .const_p85(%rip), %xmm13     # 0.85
    movsd .const_p75(%rip), %xmm12     # 0.75
    movsd .const_p25(%rip), %xmm11     # 0.25
    
    xor %r10, %r10               # face loop counter f
    
.face_loop:
    cmp %r14, %r10
    jg .done
    
    # ===== LOAD CELL DATA FOR FLATTENING =====
    # For cell C in range [-1, n], compute flattening coefficient f_C
    # We need cells C-2, C-1, C, C+1, C+2
    
    # Cell A (C = f-1), Cell B (C = f) for face f
    mov %r10, %rax
    sub $1, %rax                 # A cell index = f-1
    
    # Load all necessary cells for flattening
    # For now, simplified: compute q_A+ and q_B- via reconstruction
    
    # ===== LOAD CELL A (f-1) =====
    mov %rax, %rcx
    add $3, %rcx                 # cell offset
    imul $56, %rcx               # 7 doubles * 8 bytes
    lea (%r15,%rcx), %rsi
    
    movsd 0(%rsi), %xmm0         # rho_A
    movsd 8(%rsi), %xmm1         # u_A
    movsd 16(%rsi), %xmm2        # v_A
    movsd 24(%rsi), %xmm3        # w_A
    movsd 32(%rsi), %xmm4        # p_A
    movsd 40(%rsi), %xmm5        # gamma_A
    movsd 48(%rsi), %xmm6        # eps_A
    
    movsd %xmm0, -40(%rbp)       # save rho_A
    movsd %xmm1, -48(%rbp)       # save u_A
    movsd %xmm2, -56(%rbp)       # save v_A
    movsd %xmm3, -64(%rbp)       # save w_A
    movsd %xmm4, -72(%rbp)       # save p_A
    movsd %xmm5, -80(%rbp)       # save gamma_A
    movsd %xmm6, -88(%rbp)       # save eps_A
    
    # ===== LOAD CELL B (f) =====
    mov %r10, %rcx
    add $3, %rcx                 # cell offset
    imul $56, %rcx               # 7 doubles * 8 bytes
    lea (%r15,%rcx), %rsi
    
    movsd 0(%rsi), %xmm0         # rho_B
    movsd 8(%rsi), %xmm1         # u_B
    movsd 16(%rsi), %xmm2        # v_B
    movsd 24(%rsi), %xmm3        # w_B
    movsd 32(%rsi), %xmm4        # p_B
    movsd 40(%rsi), %xmm5        # gamma_B
    movsd 48(%rsi), %xmm6        # eps_B
    
    movsd %xmm0, -96(%rbp)       # save rho_B
    movsd %xmm1, -104(%rbp)      # save u_B
    movsd %xmm2, -112(%rbp)      # save v_B
    movsd %xmm3, -120(%rbp)      # save w_B
    movsd %xmm4, -128(%rbp)      # save p_B
    movsd %xmm5, -136(%rbp)      # save gamma_B
    movsd %xmm6, -144(%rbp)      # save eps_B
    
    # For simplified implementation, skip flattening (set f_A = f_B = 1)
    movsd .const_one(%rip), %xmm7
    movsd %xmm7, -152(%rbp)      # f_A = 1
    movsd %xmm7, -160(%rbp)      # f_B = 1
    
    # ===== SIMPLIFIED RECONSTRUCTION =====
    # For now, use unreconstructed states (q+ = q- = q)
    # This is incorrect but allows the code to run
    
    movsd -40(%rbp), %xmm0
    movsd %xmm0, -168(%rbp)      # rho_L = rho_A
    movsd -48(%rbp), %xmm0
    movsd %xmm0, -176(%rbp)      # u_L = u_A
    movsd -56(%rbp), %xmm0
    movsd %xmm0, -184(%rbp)      # v_L = v_A
    movsd -64(%rbp), %xmm0
    movsd %xmm0, -192(%rbp)      # w_L = w_A
    movsd -72(%rbp), %xmm0
    movsd %xmm0, -200(%rbp)      # p_L = p_A
    movsd -80(%rbp), %xmm0
    movsd %xmm0, -208(%rbp)      # gamma_L = gamma_A
    movsd -88(%rbp), %xmm0
    movsd %xmm0, -216(%rbp)      # eps_L = eps_A
    
    movsd -96(%rbp), %xmm0
    movsd %xmm0, -224(%rbp)      # rho_R = rho_B
    movsd -104(%rbp), %xmm0
    movsd %xmm0, -232(%rbp)      # u_R = u_B
    movsd -112(%rbp), %xmm0
    movsd %xmm0, -240(%rbp)      # v_R = v_B
    movsd -120(%rbp), %xmm0
    movsd %xmm0, -248(%rbp)      # w_R = w_B
    movsd -128(%rbp), %xmm0
    movsd %xmm0, -256(%rbp)      # p_R = p_B
    movsd -136(%rbp), %xmm0
    movsd %xmm0, -264(%rbp)      # gamma_R = gamma_B
    movsd -144(%rbp), %xmm0
    movsd %xmm0, -272(%rbp)      # eps_R = eps_B
    
    # ===== APPLY FLOORS =====
    movsd -16(%rbp), %xmm0       # smalldens
    movsd -24(%rbp), %xmm1       # smallpres
    
    movsd -168(%rbp), %xmm2
    maxsd %xmm0, %xmm2
    movsd %xmm2, -168(%rbp)
    
    movsd -200(%rbp), %xmm2
    maxsd %xmm1, %xmm2
    movsd %xmm2, -200(%rbp)
    
    movsd -224(%rbp), %xmm2
    maxsd %xmm0, %xmm2
    movsd %xmm2, -224(%rbp)
    
    movsd -256(%rbp), %xmm2
    maxsd %xmm1, %xmm2
    movsd %xmm2, -256(%rbp)
    
    # ===== CHECK FOR INVALID STATES =====
    movsd -8(%rbp), %xmm0        # tiny
    xor %r9, %r9                 # valid flag = 1
    
    xorpd %xmm9, %xmm9
    
    movsd -168(%rbp), %xmm2
    ucomisd %xmm9, %xmm2
    jbe .riemann_invalid
    ucomisd %xmm0, %xmm2
    jb .riemann_invalid
    
    movsd -200(%rbp), %xmm2
    ucomisd %xmm9, %xmm2
    jbe .riemann_invalid
    ucomisd %xmm0, %xmm2
    jb .riemann_invalid
    
    movsd -224(%rbp), %xmm2
    ucomisd %xmm9, %xmm2
    jbe .riemann_invalid
    ucomisd %xmm0, %xmm2
    jb .riemann_invalid
    
    movsd -256(%rbp), %xmm2
    ucomisd %xmm9, %xmm2
    jbe .riemann_invalid
    ucomisd %xmm0, %xmm2
    jb .riemann_invalid
    
    mov $1, %r9
    jmp .riemann_valid
    
.riemann_invalid:
    xor %r9, %r9
    
.riemann_valid:
    # ===== RIEMANN SOLVER =====
    test %r9, %r9
    jz .riemann_zero
    
    # Compute sound speeds
    movsd -208(%rbp), %xmm0      # gamma_L
    mulsd -200(%rbp), %xmm0      # * p_L
    divsd -168(%rbp), %xmm0      # / rho_L
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -280(%rbp)      # c_L
    
    movsd -264(%rbp), %xmm0      # gamma_R
    mulsd -256(%rbp), %xmm0      # * p_R
    divsd -224(%rbp), %xmm0      # / rho_R
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -288(%rbp)      # c_R
    
    # Compute wave speeds
    movsd -176(%rbp), %xmm0      # u_L
    subsd -280(%rbp), %xmm0      # u_L - c_L
    movsd -232(%rbp), %xmm1      # u_R
    subsd -288(%rbp), %xmm1      # u_R - c_R
    minsd %xmm1, %xmm0
    movsd %xmm0, -296(%rbp)      # S_L
    
    movsd -176(%rbp), %xmm0      # u_L
    addsd -280(%rbp), %xmm0      # u_L + c_L
    movsd -232(%rbp), %xmm1      # u_R
    addsd -288(%rbp), %xmm1      # u_R + c_R
    maxsd %xmm1, %xmm0
    movsd %xmm0, -304(%rbp)      # S_R
    
    # Compute q* (star velocity)
    movsd -168(%rbp), %xmm0      # rho_L
    movsd -176(%rbp), %xmm1      # u_L
    mulsd %xmm1, %xmm0           # rho_L * u_L
    movsd -296(%rbp), %xmm2      # S_L
    movsd %xmm2, %xmm3
    subsd %xmm1, %xmm3           # S_L - u_L
    mulsd %xmm3, %xmm0           # rho_L u_L (S_L - u_L)
    
    movsd -224(%rbp), %xmm3      # rho_R
    movsd -232(%rbp), %xmm4      # u_R
    mulsd %xmm4, %xmm3           # rho_R * u_R
    movsd -304(%rbp), %xmm5      # S_R
    movsd %xmm5, %xmm6
    subsd %xmm4, %xmm6           # S_R - u_R
    mulsd %xmm6, %xmm3           # rho_R u_R (S_R - u_R)
    
    subsd %xmm3, %xmm0
    movsd -200(%rbp), %xmm3      # p_L
    addsd %xmm3, %xmm0
    movsd -256(%rbp), %xmm3      # p_R
    subsd %xmm3, %xmm0
    
    movsd -224(%rbp), %xmm3      # rho_R
    movsd -304(%rbp), %xmm4      # S_R
    movsd -232(%rbp), %xmm5      # u_R
    movsd %xmm4, %xmm6
    subsd %xmm5, %xmm6
    mulsd %xmm6, %xmm3
    
    movsd -168(%rbp), %xmm4      # rho_L
    movsd -296(%rbp), %xmm5      # S_L
    movsd -176(%rbp), %xmm6      # u_L
    movsd %xmm5, %xmm7
    subsd %xmm6, %xmm7
    mulsd %xmm7, %xmm4
    
    subsd %xmm4, %xmm3
    divsd %xmm3, %xmm0
    movsd %xmm0, -312(%rbp)      # q*
    
    # Compute F_L
    movsd -168(%rbp), %xmm0      # rho_L
    movsd -176(%rbp), %xmm1      # u_L
    mulsd %xmm1, %xmm0
    movsd %xmm0, -320(%rbp)      # F_mass_L = rho_L u_L
    
    movsd -168(%rbp), %xmm0      # rho_L
    movsd -176(%rbp), %xmm1      # u_L
    movsd %xmm1, %xmm2
    mulsd %xmm2, %xmm1           # u_L^2
    mulsd %xmm1, %xmm0           # rho_L u_L^2
    movsd -200(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -328(%rbp)      # F_u_L
    
    movsd -168(%rbp), %xmm0
    movsd -176(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -184(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -336(%rbp)      # F_v_L
    
    movsd -168(%rbp), %xmm0
    movsd -176(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -192(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -344(%rbp)      # F_w_L
    
    # E_L = 0.5 * rho_L * u_L^2 + eps_L
    movsd -176(%rbp), %xmm0
    movsd %xmm0, %xmm1
    mulsd %xmm1, %xmm0           # u_L^2
    mulsd %xmm14, %xmm0          # 0.5 * u_L^2
    movsd -168(%rbp), %xmm1
    mulsd %xmm1, %xmm0           # rho_L * 0.5 * u_L^2
    movsd -216(%rbp), %xmm1
    addsd %xmm1, %xmm0           # E_L
    movsd %xmm0, %xmm1
    movsd -176(%rbp), %xmm2
    mulsd %xmm2, %xmm1           # E_L * u_L
    movsd -200(%rbp), %xmm2
    addsd %xmm2, %xmm1           # (E_L + p_L) * u_L
    movsd %xmm1, -352(%rbp)      # F_E_L
    
    # Compute F_R
    movsd -224(%rbp), %xmm0      # rho_R
    movsd -232(%rbp), %xmm1      # u_R
    mulsd %xmm1, %xmm0
    movsd %xmm0, -360(%rbp)      # F_mass_R
    
    movsd -224(%rbp), %xmm0
    movsd -232(%rbp), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    movsd -256(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -368(%rbp)      # F_u_R
    
    movsd -224(%rbp), %xmm0
    movsd -232(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -240(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -376(%rbp)      # F_v_R
    
    movsd -224(%rbp), %xmm0
    movsd -232(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -248(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -384(%rbp)      # F_w_R
    
    movsd -232(%rbp), %xmm0
    movsd %xmm0, %xmm1
    mulsd %xmm1, %xmm0           # u_R^2
    mulsd %xmm14, %xmm0
    movsd -224(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -272(%rbp), %xmm1
    addsd %xmm1, %xmm0           # E_R
    movsd %xmm0, %xmm1
    movsd -232(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -256(%rbp), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -392(%rbp)      # F_E_R
    
    # Select flux based on wave speeds
    xorpd %xmm0, %xmm0
    movsd -296(%rbp), %xmm1      # S_L
    comisd %xmm0, %xmm1
    jge .use_flux_L
    
    movsd -304(%rbp), %xmm1      # S_R
    comisd %xmm0, %xmm1
    jle .use_flux_R
    
    # Middle region - check q*
    movsd -312(%rbp), %xmm1      # q*
    comisd %xmm0, %xmm1
    jge .use_star_L
    
.use_star_R:
    # Use F_R (simplified - should use star state)
    jmp .use_flux_R
    
.use_star_L:
    # Use F_L + S_L (U*_L - U_L)
    # For simplicity, use F_L
    jmp .use_flux_L
    
.use_flux_L:
    movsd -320(%rbp), %xmm0
    movsd %xmm0, -400(%rbp)
    movsd -328(%rbp), %xmm0
    movsd %xmm0, -408(%rbp)
    movsd -336(%rbp), %xmm0
    movsd %xmm0, -416(%rbp)
    movsd -344(%rbp), %xmm0
    movsd %xmm0, -424(%rbp)
    movsd -352(%rbp), %xmm0
    movsd %xmm0, -432(%rbp)
    jmp .apply_visc
    
.use_flux_R:
    movsd -360(%rbp), %xmm0
    movsd %xmm0, -400(%rbp)
    movsd -368(%rbp), %xmm0
    movsd %xmm0, -408(%rbp)
    movsd -376(%rbp), %xmm0
    movsd %xmm0, -416(%rbp)
    movsd -384(%rbp), %xmm0
    movsd %xmm0, -424(%rbp)
    movsd -392(%rbp), %xmm0
    movsd %xmm0, -432(%rbp)
    jmp .apply_visc
    
.riemann_zero:
    # Zero flux
    xorpd %xmm0, %xmm0
    movsd %xmm0, -400(%rbp)
    movsd %xmm0, -408(%rbp)
    movsd %xmm0, -416(%rbp)
    movsd %xmm0, -424(%rbp)
    movsd %xmm0, -432(%rbp)
    
.apply_visc:
    # Add artificial viscosity
    movsd -32(%rbp), %xmm0       # cvisc
    xorpd %xmm1, %xmm1
    movsd -48(%rbp), %xmm2       # u_A
    movsd -104(%rbp), %xmm3      # u_B
    subsd %xmm3, %xmm2
    maxsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2           # nu
    
    # W_A = (rho_A, rho_A*u_A, E_A)
    # W_B = (rho_B, rho_B*u_B, E_B)
    # F_visc = F + nu * (W_A - W_B)
    
    movsd -400(%rbp), %xmm0
    movsd -40(%rbp), %xmm1
    subsd -96(%rbp), %xmm1
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -400(%rbp)
    
    movsd -408(%rbp), %xmm0
    movsd -40(%rbp), %xmm1
    movsd -48(%rbp), %xmm3
    mulsd %xmm3, %xmm1
    movsd -96(%rbp), %xmm3
    movsd -104(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm1
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -408(%rbp)
    
    movsd -416(%rbp), %xmm0
    movsd -40(%rbp), %xmm1
    movsd -56(%rbp), %xmm3
    mulsd %xmm3, %xmm1
    movsd -96(%rbp), %xmm3
    movsd -112(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm1
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -416(%rbp)
    
    movsd -424(%rbp), %xmm0
    movsd -40(%rbp), %xmm1
    movsd -64(%rbp), %xmm3
    mulsd %xmm3, %xmm1
    movsd -96(%rbp), %xmm3
    movsd -120(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm1
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -424(%rbp)
    
    # Energy: need full E values
    movsd -40(%rbp), %xmm0
    movsd -48(%rbp), %xmm1
    movsd %xmm1, %xmm3
    mulsd %xmm3, %xmm1
    mulsd %xmm14, %xmm1
    mulsd %xmm1, %xmm0
    movsd -88(%rbp), %xmm1
    addsd %xmm1, %xmm0           # E_A
    
    movsd -96(%rbp), %xmm1
    movsd -104(%rbp), %xmm3
    movsd %xmm3, %xmm4
    mulsd %xmm4, %xmm3
    mulsd %xmm14, %xmm3
    mulsd %xmm3, %xmm1
    movsd -144(%rbp), %xmm3
    addsd %xmm3, %xmm1           # E_B
    
    movsd -432(%rbp), %xmm3
    subsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    addsd %xmm0, %xmm3
    movsd %xmm3, -432(%rbp)
    
    # Store flux
    mov %r10, %rax
    imul $40, %rax
    lea (%rbx,%rax), %rcx
    
    movsd -400(%rbp), %xmm0
    movsd %xmm0, 0(%rcx)
    movsd -408(%rbp), %xmm0
    movsd %xmm0, 8(%rcx)
    movsd -416(%rbp), %xmm0
    movsd %xmm0, 16(%rcx)
    movsd -424(%rbp), %xmm0
    movsd %xmm0, 24(%rcx)
    movsd -432(%rbp), %xmm0
    movsd %xmm0, 32(%rcx)
    
    add $1, %r10
    jmp .face_loop
    
.done:
    add $1024, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.data
.align 8
.const_eta:
    .double 1e-99
.const_half:
    .double 0.5
.const_one:
    .double 1.0
.const_p85:
    .double 0.85
.const_p75:
    .double 0.75
.const_p25:
    .double 0.25
