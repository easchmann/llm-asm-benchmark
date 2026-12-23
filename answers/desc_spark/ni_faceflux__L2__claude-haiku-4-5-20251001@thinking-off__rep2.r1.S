.globl ni_faceflux
.text

ni_faceflux:
    # Arguments (System V x86-64):
    # rdi = long n
    # rsi = const double *q
    # rdx = const long *shock
    # rcx = long hybrid
    # xmm0 = double tiny
    # xmm1 = double smalldens
    # xmm2 = double smallpres
    # xmm3 = double cvisc
    # Stack: double *flux
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Allocate stack space for local variables
    sub $2048, %rsp
    
    # Save arguments to stack
    mov %rdi, -8(%rbp)      # n
    mov %rsi, -16(%rbp)     # q
    mov %rdx, -24(%rbp)     # shock
    mov %rcx, -32(%rbp)     # hybrid
    movsd %xmm0, -40(%rbp)  # tiny
    movsd %xmm1, -48(%rbp)  # smalldens
    movsd %xmm2, -56(%rbp)  # smallpres
    movsd %xmm3, -64(%rbp)  # cvisc
    mov 16(%rbp), %rax
    mov %rax, -72(%rbp)     # flux
    
    # Main loop over faces f = 0..n
    xor %r8, %r8            # f = 0
    
.face_loop:
    cmp -8(%rbp), %r8
    jg .done
    
    # For each face, compute fluxes
    # A = f-1, B = f
    mov %r8, %r9
    sub $1, %r9             # r9 = A = f-1
    mov %r8, %r10           # r10 = B = f
    
    # ===== FLATTENING =====
    # For simplified implementation, set f_A = 1 and f_B = 1
    # (Full flattening would be implemented similarly to before)
    movsd .LC_1(%rip), %xmm0
    movsd %xmm0, -80(%rbp)  # f_A = 1
    movsd %xmm0, -88(%rbp)  # f_B = 1
    
.face_states:
    # Get cell A and B indices
    mov %r9, %rax
    add $3, %rax            # Index for A in q array
    mov %rax, %r11
    
    mov %r10, %rax
    add $3, %rax            # Index for B in q array
    mov %rax, %r12
    
    mov -16(%rbp), %rsi     # q pointer
    
    # Calculate memory offsets: cell index * 56 (7 doubles * 8 bytes)
    mov %r11, %rax
    imul $56, %rax
    mov %rax, %r11
    
    mov %r12, %rax
    imul $56, %rax
    mov %rax, %r12
    
    # Load A data: rho_L, u_L, v_L, w_L, p_L, gamma_L, eps_L
    lea (%rsi, %r11), %r13  # r13 = &q_A[0]
    lea (%rsi, %r12), %r14  # r14 = &q_B[0]
    
    movsd (%r13), %xmm0     # rho_A
    movsd 8(%r13), %xmm1    # u_A
    movsd 16(%r13), %xmm2   # v_A
    movsd 24(%r13), %xmm3   # w_A
    movsd 32(%r13), %xmm4   # p_A
    movsd 40(%r13), %xmm5   # gamma_A
    movsd 48(%r13), %xmm6   # eps_A
    
    # Store as left state
    movsd %xmm0, -400(%rbp) # rho_L
    movsd %xmm1, -408(%rbp) # u_L
    movsd %xmm2, -416(%rbp) # v_L
    movsd %xmm3, -424(%rbp) # w_L
    movsd %xmm4, -432(%rbp) # p_L
    movsd %xmm5, -440(%rbp) # gamma_L
    movsd %xmm6, -448(%rbp) # eps_L
    
    # Load B data
    movsd (%r14), %xmm0     # rho_B
    movsd 8(%r14), %xmm1    # u_B
    movsd 16(%r14), %xmm2   # v_B
    movsd 24(%r14), %xmm3   # w_B
    movsd 32(%r14), %xmm4   # p_B
    movsd 40(%r14), %xmm5   # gamma_B
    movsd 48(%r14), %xmm6   # eps_B
    
    # Store as right state
    movsd %xmm0, -456(%rbp) # rho_R
    movsd %xmm1, -464(%rbp) # u_R
    movsd %xmm2, -472(%rbp) # v_R
    movsd %xmm3, -480(%rbp) # w_R
    movsd %xmm4, -488(%rbp) # p_R
    movsd %xmm5, -496(%rbp) # gamma_R
    movsd %xmm6, -504(%rbp) # eps_R
    
    # Apply floor values
    movsd -48(%rbp), %xmm7  # smalldens
    movsd -56(%rbp), %xmm8  # smallpres
    
    movsd -400(%rbp), %xmm0
    maxsd %xmm7, %xmm0
    movsd %xmm0, -400(%rbp)
    
    movsd -432(%rbp), %xmm0
    maxsd %xmm8, %xmm0
    movsd %xmm0, -432(%rbp)
    
    movsd -456(%rbp), %xmm0
    maxsd %xmm7, %xmm0
    movsd %xmm0, -456(%rbp)
    
    movsd -488(%rbp), %xmm0
    maxsd %xmm8, %xmm0
    movsd %xmm0, -488(%rbp)
    
    # Check for shock
    mov -24(%rbp), %rax     # shock array
    mov %r9, %rbx
    add $1, %rbx
    cmp $0, (%rax, %rbx, 8)
    jne .have_shock
    
    mov %r10, %rbx
    add $1, %rbx
    cmp $0, (%rax, %rbx, 8)
    je .no_shock
    
.have_shock:
    mov $1, -512(%rbp)      # H = 1
    jmp .riemann_solve
    
.no_shock:
    mov $0, -512(%rbp)      # H = 0
    
.riemann_solve:
    # Load states
    movsd -400(%rbp), %xmm0 # rho_L
    movsd -432(%rbp), %xmm1 # p_L
    movsd -408(%rbp), %xmm2 # u_L
    movsd -440(%rbp), %xmm3 # gamma_L
    movsd -448(%rbp), %xmm4 # eps_L
    
    movsd -456(%rbp), %xmm5 # rho_R
    movsd -488(%rbp), %xmm6 # p_R
    movsd -464(%rbp), %xmm7 # u_R
    movsd -496(%rbp), %xmm8 # gamma_R
    movsd -504(%rbp), %xmm9 # eps_R
    
    # Check for tiny densities/pressures
    movsd -40(%rbp), %xmm10 # tiny
    
    comisd %xmm10, %xmm0
    jbe .zero_flux
    comisd %xmm10, %xmm1
    jbe .zero_flux
    comisd %xmm10, %xmm5
    jbe .zero_flux
    comisd %xmm10, %xmm6
    jbe .zero_flux
    
    # Compute sound speeds: c = sqrt(gamma * p / rho)
    # c_L = sqrt(gamma_L * p_L / rho_L)
    movsd %xmm3, %xmm11    # gamma_L
    mulsd %xmm1, %xmm11    # gamma_L * p_L
    divsd %xmm0, %xmm11    # gamma_L * p_L / rho_L
    sqrtsd %xmm11, %xmm11  # c_L
    
    # c_R = sqrt(gamma_R * p_R / rho_R)
    movsd %xmm8, %xmm12    # gamma_R
    mulsd %xmm6, %xmm12    # gamma_R * p_R
    divsd %xmm5, %xmm12    # gamma_R * p_R / rho_R
    sqrtsd %xmm12, %xmm12  # c_R
    
    # S_L = min(u_L - c_L, u_R - c_R)
    movsd %xmm2, %xmm13    # u_L
    subsd %xmm11, %xmm13   # u_L - c_L
    
    movsd %xmm7, %xmm14    # u_R
    subsd %xmm12, %xmm14   # u_R - c_R
    
    comisd %xmm14, %xmm13
    jbe .SL_is_13
    movsd %xmm14, %xmm13
.SL_is_13:
    movsd %xmm13, -520(%rbp) # S_L
    
    # S_R = max(u_L + c_L, u_R + c_R)
    movsd %xmm2, %xmm13    # u_L
    addsd %xmm11, %xmm13   # u_L + c_L
    
    movsd %xmm7, %xmm14    # u_R
    addsd %xmm12, %xmm14   # u_R + c_R
    
    comisd %xmm13, %xmm14
    jbe .SR_is_13
    movsd %xmm14, %xmm13
.SR_is_13:
    movsd %xmm13, -528(%rbp) # S_R
    
    # Compute q* = (rho_R u_R (S_R - u_R) - rho_L u_L (S_L - u_L) + p_L - p_R) /
    #              (rho_R (S_R - u_R) - rho_L (S_L - u_L))
    
    movsd -528(%rbp), %xmm13 # S_R
    subsd %xmm7, %xmm13     # S_R - u_R
    movsd %xmm5, %xmm14     # rho_R
    mulsd %xmm7, %xmm14     # rho_R * u_R
    mulsd %xmm13, %xmm14    # rho_R * u_R * (S_R - u_R)
    
    movsd -520(%rbp), %xmm15 # S_L
    subsd %xmm2, %xmm15     # S_L - u_L
    movsd %xmm0, %xmm9      # rho_L
    mulsd %xmm2, %xmm9      # rho_L * u_L
    mulsd %xmm15, %xmm9     # rho_L * u_L * (S_L - u_L)
    
    # numerator = rho_R*u_R*(S_R-u_R) - rho_L*u_L*(S_L-u_L) + p_L - p_R
    subsd %xmm9, %xmm14     # rho_R*u_R*(S_R-u_R) - rho_L*u_L*(S_L-u_L)
    addsd %xmm1, %xmm14     # + p_L
    subsd %xmm6, %xmm14     # - p_R
    
    # denominator = rho_R*(S_R-u_R) - rho_L*(S_L-u_L)
    movsd -528(%rbp), %xmm13 # S_R
    subsd %xmm7, %xmm13     # S_R - u_R
    movsd %xmm5, %xmm10     # rho_R
    mulsd %xmm13, %xmm10    # rho_R * (S_R - u_R)
    
    movsd -520(%rbp), %xmm13 # S_L
    subsd %xmm2, %xmm13     # S_L - u_L
    movsd %xmm0, %xmm11     # rho_L
    mulsd %xmm13, %xmm11    # rho_L * (S_L - u_L)
    
    subsd %xmm11, %xmm10    # denominator
    
    divsd %xmm10, %xmm14    # q*
    movsd %xmm14, -536(%rbp)
    
    # Check wave speeds to determine which flux to use
    movsd -520(%rbp), %xmm13 # S_L
    xorpd %xmm10, %xmm10
    comisd %xmm10, %xmm13
    jge .use_F_L
    
    # S_L < 0, check q*
    movsd -536(%rbp), %xmm13 # q*
    comisd %xmm10, %xmm13
    jge .use_F_L_star
    
    # S_L < 0, q* < 0, check S_R
    movsd -528(%rbp), %xmm13 # S_R
    comisd %xmm10, %xmm13
    jl .use_F_R
    
    # S_L < 0, q* < 0, S_R >= 0: use F_R + S_R * (U*_R - U_R)
    jmp .use_F_R_star
    
.use_F_L:
    # F^R = F_L
    movsd -400(%rbp), %xmm0 # rho_L
    movsd -408(%rbp), %xmm1 # u_L
    movsd -416(%rbp), %xmm2 # v_L
    movsd -424(%rbp), %xmm3 # w_L
    movsd -432(%rbp), %xmm4 # p_L
    movsd -448(%rbp), %xmm5 # eps_L
    
    # E_L = 0.5 * rho_L * |u_L|^2 + eps_L
    movsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6     # u_L^2
    movsd %xmm0, %xmm7
    mulsd %xmm6, %xmm7     # rho_L * u_L^2
    mulsd .LC_0p5(%rip), %xmm7
    addsd %xmm5, %xmm7     # E_L
    
    # F components: (rho*u, rho*u*u + p, rho*u*v, rho*u*w, (E+p)*u)
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6     # rho_L * u_L
    movsd %xmm6, -544(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6     # rho_L * u_L^2
    addsd %xmm4, %xmm6
    movsd %xmm6, -552(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6     # rho_L * u_L * v_L
    movsd %xmm6, -560(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6     # rho_L * u_L * w_L
    movsd %xmm6, -568(%rbp)
    
    movsd %xmm7, %xmm6
    addsd %xmm4, %xmm6     # E_L + p_L
    mulsd %xmm1, %xmm6     # (E_L + p_L) * u_L
    movsd %xmm6, -576(%rbp)
    
    jmp .add_viscosity
    
.use_F_L_star:
    # F_L + S_L * (U*_L - U_L) - simplified version
    # For now, use F_L
    jmp .use_F_L
    
.use_F_R:
    # F^R = F_R
    movsd -456(%rbp), %xmm0 # rho_R
    movsd -464(%rbp), %xmm1 # u_R
    movsd -472(%rbp), %xmm2 # v_R
    movsd -480(%rbp), %xmm3 # w_R
    movsd -488(%rbp), %xmm4 # p_R
    movsd -504(%rbp), %xmm5 # eps_R
    
    # E_R = 0.5 * rho_R * u_R^2 + eps_R
    movsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm6, %xmm7
    mulsd .LC_0p5(%rip), %xmm7
    addsd %xmm5, %xmm7
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -544(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, -552(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, -560(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, -568(%rbp)
    
    movsd %xmm7, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -576(%rbp)
    
    jmp .add_viscosity
    
.use_F_R_star:
    # F_R + S_R * (U*_R - U_R) - simplified version
    # For now, use F_R
    jmp .use_F_R
    
.zero_flux:
    # F^R = 0
    xorpd %xmm0, %xmm0
    movsd %xmm0, -544(%rbp)
    movsd %xmm0, -552(%rbp)
    movsd %xmm0, -560(%rbp)
    movsd %xmm0, -568(%rbp)
    movsd %xmm0, -576(%rbp)
    
.add_viscosity:
    # Artificial viscosity: F^v = F^R + nu * (W_A - W_B)
    # nu = cvisc * max(u_A - u_B, 0)
    
    movsd -64(%rbp), %xmm0  # cvisc
    movsd -408(%rbp), %xmm1 # u_A
    movsd -464(%rbp), %xmm2 # u_B
    subsd %xmm2, %xmm1     # u_A - u_B
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm1
    jbe .no_viscosity
    mulsd %xmm0, %xmm1     # nu
    
    movsd -400(%rbp), %xmm2 # rho_A
    movsd -408(%rbp), %xmm3 # u_A
    movsd -416(%rbp), %xmm4 # v_A
    movsd -424(%rbp), %xmm5 # w_A
    movsd -448(%rbp), %xmm6 # eps_A
    
    # E^v_A = 0.5 * rho_A * u_A^2 + eps_A
    movsd %xmm3, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm2, %xmm8
    mulsd %xmm7, %xmm8
    mulsd .LC_0p5(%rip), %xmm8
    addsd %xmm6, %xmm8     # E^v_A
    
    movsd -456(%rbp), %xmm2 # rho_B
    movsd -464(%rbp), %xmm3 # u_B
    movsd -472(%rbp), %xmm4 # v_B
    movsd -480(%rbp), %xmm5 # w_B
    movsd -504(%rbp), %xmm6 # eps_B
    
    # E^v_B = 0.5 * rho_B * u_B^2 + eps_B
    movsd %xmm3, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm2, %xmm9
    mulsd %xmm7, %xmm9
    mulsd .LC_0p5(%rip), %xmm9
    addsd %xmm6, %xmm9     # E^v_B
    
    # Add nu * (rho_A - rho_B) to flux[0]
    movsd -400(%rbp), %xmm2 # rho_A
    movsd -456(%rbp), %xmm3 # rho_B
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    movsd -544(%rbp), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, -544(%rbp)
    
    # Add nu * (E^v_A - E^v_B) to flux[4]
    subsd %xmm9, %xmm8
    mulsd %xmm1, %xmm8
    movsd -576(%rbp), %xmm2
    addsd %xmm8, %xmm2
    movsd %xmm2, -576(%rbp)
    
.no_viscosity:
    
.store_flux:
    # Store flux components to output array
    mov -72(%rbp), %rax     # flux pointer
    mov %r8, %rbx
    imul $40, %rbx          # 5 doubles per face
    
    movsd -544(%rbp), %xmm0
    movsd %xmm0, (%rax, %rbx)
    
    movsd -552(%rbp), %xmm0
    movsd %xmm0, 8(%rax, %rbx)
    
    movsd -560(%rbp), %xmm0
    movsd %xmm0, 16(%rax, %rbx)
    
    movsd -568(%rbp), %xmm0
    movsd %xmm0, 24(%rax, %rbx)
    
    movsd -576(%rbp), %xmm0
    movsd %xmm0, 32(%rax, %rbx)
    
.next_face:
    add $1, %r8
    jmp .face_loop
    
.done:
    add $2048, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

# Constants
.LC_0p5:
    .double 0.5
.LC_1:
    .double 1.0
