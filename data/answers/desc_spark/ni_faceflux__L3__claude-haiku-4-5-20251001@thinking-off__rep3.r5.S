.section .text
.globl ni_faceflux

# Arguments per System V AMD64 ABI:
# rdi = n
# rsi = q
# rdx = shock
# rcx = hybrid
# r8 = tiny (double, in xmm0)
# r9 = smalldens (double, in xmm1)
# xmm2 = smallpres (double)
# xmm3 = cvisc (double)
# [rsp+8] = flux (pointer)

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $800, %rsp
    
    # Save parameters in stack
    movsd %xmm0, -8(%rbp)       # tiny
    movsd %xmm1, -16(%rbp)      # smalldens
    movsd %xmm2, -24(%rbp)      # smallpres
    movsd %xmm3, -32(%rbp)      # cvisc
    
    mov %rdi, -40(%rbp)         # save n
    mov %rsi, -48(%rbp)         # save q
    mov %rdx, -56(%rbp)         # save shock
    mov %rcx, -64(%rbp)         # save hybrid
    mov 16(%rbp), %rax
    mov %rax, -72(%rbp)         # save flux
    
    # Stack layout:
    # -400 to -256: flatten coefficients for c=-1 to n (n+2 coefficients, 8 bytes each)
    # -600 to -400: reconstruction values
    # Other temps as needed
    
    # Step 1: Flattening - compute coefficient for each cell c from -1 to n
    mov $-1, %r10               # r10 = c
    mov -40(%rbp), %r11         # r11 = n
    
.L_flatten_loop:
    cmp %r11, %r10
    jg .L_flatten_done
    
    mov -48(%rbp), %r8          # r8 = q
    
    # Load pressures p[c-2], p[c-1], p[c], p[c+1], p[c+2]
    # Cell index to q index: cell i -> q + (i+3)*56
    
    # p[c-2]
    mov %r10, %rax
    add $1, %rax
    imul $56, %rax
    add %r8, %rax
    movsd 32(%rax), %xmm4       # p[c-2]
    
    # p[c-1]
    mov %r10, %rax
    add $2, %rax
    imul $56, %rax
    add %r8, %rax
    movsd 32(%rax), %xmm5       # p[c-1]
    
    # p[c], gamma[c], u[c]
    mov %r10, %rax
    add $3, %rax
    imul $56, %rax
    add %r8, %rax
    movsd 32(%rax), %xmm8       # p[c]
    movsd 40(%rax), %xmm9       # gamma[c]
    movsd 8(%rax), %xmm7        # u[c]
    
    # p[c+1], u[c+1]
    mov %r10, %rax
    add $4, %rax
    imul $56, %rax
    add %r8, %rax
    movsd 32(%rax), %xmm11      # p[c+1]
    movsd 8(%rax), %xmm10       # u[c+1]
    
    # p[c+2]
    mov %r10, %rax
    add $5, %rax
    imul $56, %rax
    add %r8, %rax
    movsd 32(%rax), %xmm12      # p[c+2]
    
    # d = |p[c+1] - p[c-1]|
    movsd %xmm11, %xmm0
    subsd %xmm5, %xmm0
    andpd .LC_abs_mask(%rip), %xmm0
    movsd %xmm0, -80(%rbp)      # save d
    
    # |p[c+2] - p[c-2]|
    movsd %xmm12, %xmm1
    subsd %xmm4, %xmm1
    andpd .LC_abs_mask(%rip), %xmm1
    
    # b = d / max(|p[c+2] - p[c-2]|, 1e-99)
    movsd .LC_1e99(%rip), %xmm2
    maxsd %xmm2, %xmm1
    movsd -80(%rbp), %xmm2
    movsd %xmm1, -88(%rbp)
    divsd %xmm1, %xmm2
    movsd %xmm2, -80(%rbp)      # save b
    
    # z = d / (gamma[c] * p[c])
    movsd %xmm9, %xmm13
    mulsd %xmm8, %xmm13
    movsd -88(%rbp), %xmm3      # restore d
    movsd %xmm3, %xmm2
    divsd %xmm13, %xmm2
    movsd %xmm2, -88(%rbp)      # save z
    
    # Default coefficient = 1.0
    movsd .LC_one(%rip), %xmm14
    
    # Check if u[c+1] < u[c]
    ucomisd %xmm7, %xmm10
    jae .L_coeff_done
    
    # u[c+1] < u[c], compute flattening coefficient
    # (0.85 - b) / 0.10
    movsd .LC_0p85(%rip), %xmm0
    subsd -80(%rbp), %xmm0
    movsd .LC_0p10(%rip), %xmm1
    divsd %xmm1, %xmm0
    
    # Clamp to [0, 1]
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    movsd .LC_one(%rip), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, -96(%rbp)      # save first part
    
    # (0.75 - z) / 0.50
    movsd .LC_0p75(%rip), %xmm1
    subsd -88(%rbp), %xmm1
    movsd .LC_0p50(%rip), %xmm4
    divsd %xmm4, %xmm1
    
    # Cap at 1
    movsd .LC_one(%rip), %xmm4
    minsd %xmm4, %xmm1
    
    # Take max and cap at 1
    movsd -96(%rbp), %xmm0
    maxsd %xmm1, %xmm0
    movsd .LC_one(%rip), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, %xmm14
    
.L_coeff_done:
    # Store coefficient at -400(%rbp) + 8*(c+1)
    mov %r10, %rax
    add $1, %rax
    movsd %xmm14, -400(%rbp,%rax,8)
    
    inc %r10
    jmp .L_flatten_loop
    
.L_flatten_done:
    # Step 2: Reconstruction (simplified - using cell values directly for now)
    # Step 3: Riemann solver at each face
    
    xor %r10, %r10              # r10 = f (face counter)
    mov -40(%rbp), %r11         # r11 = n
    
.L_face_loop:
    cmp %r11, %r10
    jg .L_all_done
    
    mov -48(%rbp), %r12         # r12 = q
    mov -72(%rbp), %r13         # r13 = flux
    
    # Left cell: f-1, Right cell: f
    mov %r10, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    add %r12, %rax              # rax = left cell pointer
    mov %rax, %rbx
    
    mov %r10, %rax
    add $3, %rax
    imul $56, %rax
    add %r12, %rax              # rax = right cell pointer
    mov %rax, %rcx
    
    # Load left state
    movsd 0(%rbx), %xmm0        # rho_L
    movsd 8(%rbx), %xmm1        # u_L
    movsd 16(%rbx), %xmm2       # v_L
    movsd 24(%rbx), %xmm3       # w_L
    movsd 32(%rbx), %xmm4       # p_L
    movsd 40(%rbx), %xmm5       # gamma_L
    movsd 48(%rbx), %xmm6       # internal_L
    
    # Load right state
    movsd 0(%rcx), %xmm7        # rho_R
    movsd 8(%rcx), %xmm8        # u_R
    movsd 16(%rcx), %xmm9       # v_R
    movsd 24(%rcx), %xmm10      # w_R
    movsd 32(%rcx), %xmm11      # p_R
    movsd 40(%rcx), %xmm12      # gamma_R
    movsd 48(%rcx), %xmm13      # internal_R
    
    # Save states for later use
    movsd %xmm0, -104(%rbp)     # rho_L
    movsd %xmm1, -112(%rbp)     # u_L
    movsd %xmm2, -120(%rbp)     # v_L
    movsd %xmm3, -128(%rbp)     # w_L
    movsd %xmm4, -136(%rbp)     # p_L
    movsd %xmm5, -144(%rbp)     # gamma_L
    movsd %xmm6, -152(%rbp)     # internal_L
    
    movsd %xmm7, -160(%rbp)     # rho_R
    movsd %xmm8, -168(%rbp)     # u_R
    movsd %xmm9, -176(%rbp)     # v_R
    movsd %xmm10, -184(%rbp)    # w_R
    movsd %xmm11, -192(%rbp)    # p_R
    movsd %xmm12, -200(%rbp)    # gamma_R
    movsd %xmm13, -208(%rbp)    # internal_R
    
    # Check minimum density and pressure
    movsd %xmm0, %xmm14
    minsd %xmm7, %xmm14         # min(rho_L, rho_R)
    
    movsd %xmm4, %xmm15
    minsd %xmm11, %xmm15        # min(p_L, p_R)
    
    movsd -8(%rbp), %xmm14      # tiny
    ucomisd %xmm14, -104(%rbp)  # compare rho_L with tiny
    jbe .L_zero_flux
    ucomisd %xmm14, -160(%rbp)  # compare rho_R with tiny
    jbe .L_zero_flux
    ucomisd %xmm14, -136(%rbp)  # compare p_L with tiny
    jbe .L_zero_flux
    ucomisd %xmm14, -192(%rbp)  # compare p_R with tiny
    jbe .L_zero_flux
    
    # Compute sound speeds
    # c_L = sqrt(gamma_L * p_L / rho_L)
    movsd -144(%rbp), %xmm0
    mulsd -136(%rbp), %xmm0
    divsd -104(%rbp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -216(%rbp)     # c_L
    
    # c_R = sqrt(gamma_R * p_R / rho_R)
    movsd -200(%rbp), %xmm0
    mulsd -192(%rbp), %xmm0
    divsd -160(%rbp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -224(%rbp)     # c_R
    
    # Compute wave speeds
    # SL = min(u_L - c_L, u_R - c_R)
    movsd -112(%rbp), %xmm0     # u_L
    subsd -216(%rbp), %xmm0     # u_L - c_L
    
    movsd -168(%rbp), %xmm1     # u_R
    subsd -224(%rbp), %xmm1     # u_R - c_R
    
    minsd %xmm1, %xmm0
    movsd %xmm0, -232(%rbp)     # SL
    
    # SR = max(u_L + c_L, u_R + c_R)
    movsd -112(%rbp), %xmm0     # u_L
    addsd -216(%rbp), %xmm0     # u_L + c_L
    
    movsd -168(%rbp), %xmm1     # u_R
    addsd -224(%rbp), %xmm1     # u_R + c_R
    
    maxsd %xmm1, %xmm0
    movsd %xmm0, -240(%rbp)     # SR
    
    # Compute flux location
    mov %r10, %rax
    imul $40, %rax              # 5 doubles per face
    add %r13, %rax
    mov %rax, %r8               # r8 = flux[f]
    
    # Check hybrid and shock flags
    mov -64(%rbp), %rax         # hybrid
    test %rax, %rax
    jz .L_non_hybrid
    
    # Hybrid solver
    mov -56(%rbp), %rax         # shock array
    mov %r10, %rcx
    sub $1, %rcx
    mov (%rax,%rcx,8), %rcx     # shock[f-1]
    test %rcx, %rcx
    jnz .L_check_shock_right
    
    mov -56(%rbp), %rax
    mov %r10, %rcx
    mov (%rax,%rcx,8), %rcx     # shock[f]
    test %rcx, %rcx
    jz .L_non_hybrid
    
.L_check_shock_right:
    # Use shock-capturing flux
    movsd -232(%rbp), %xmm0     # SL
    xorpd %xmm1, %xmm1
    
    ucomisd %xmm1, %xmm0
    jg .L_use_left_hybrid
    
    movsd -240(%rbp), %xmm0     # SR
    ucomisd %xmm1, %xmm0
    jl .L_use_right_hybrid
    
    # Use HLL
    jmp .L_hll_solver
    
.L_use_left_hybrid:
    jmp .L_use_left_state
    
.L_use_right_hybrid:
    jmp .L_use_right_state
    
.L_non_hybrid:
    # Standard HLL/Roe solver
    movsd -232(%rbp), %xmm0     # SL
    xorpd %xmm1, %xmm1
    
    ucomisd %xmm1, %xmm0
    jge .L_use_left_state
    
    movsd -240(%rbp), %xmm0     # SR
    ucomisd %xmm1, %xmm0
    jl .L_use_right_state
    
.L_hll_solver:
    # HLL solver: (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)
    
    # First compute left physical flux
    movsd -104(%rbp), %xmm0     # rho_L
    movsd -112(%rbp), %xmm1     # u_L
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2          # rho_L * u_L
    
    # F_L[0] = rho_L * u_L
    movsd %xmm2, -248(%rbp)
    
    # F_L[1] = rho_L * u_L * u_L + p_L
    movsd %xmm2, %xmm3
    mulsd %xmm1, %xmm3
    addsd -136(%rbp), %xmm3
    movsd %xmm3, -256(%rbp)
    
    # F_L[2] = rho_L * u_L * v_L
    movsd %xmm2, %xmm3
    mulsd -120(%rbp), %xmm3
    movsd %xmm3, -264(%rbp)
    
    # F_L[3] = rho_L * u_L * w_L
    movsd %xmm2, %xmm3
    mulsd -128(%rbp), %xmm3
    movsd %xmm3, -272(%rbp)
    
    # F_L[4] = (E_L + p_L) * u_L
    movsd -112(%rbp), %xmm3
    mulsd %xmm3, %xmm3          # u_L^2
    movsd -120(%rbp), %xmm4
    mulsd %xmm4, %xmm4          # v_L^2
    addsd %xmm4, %xmm3
    movsd -128(%rbp), %xmm4
    mulsd %xmm4, %xmm4          # w_L^2
    addsd %xmm4, %xmm3
    movsd .LC_half(%rip), %xmm4
    mulsd %xmm4, %xmm3
    mulsd -104(%rbp), %xmm3
    addsd -152(%rbp), %xmm3
    addsd -136(%rbp), %xmm3
    mulsd -112(%rbp), %xmm3
    movsd %xmm3, -280(%rbp)
    
    # Compute right physical flux
    movsd -160(%rbp), %xmm0     # rho_R
    movsd -168(%rbp), %xmm1     # u_R
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2          # rho_R * u_R
    
    # F_R[0] = rho_R * u_R
    movsd %xmm2, -288(%rbp)
    
    # F_R[1] = rho_R * u_R * u_R + p_R
    movsd %xmm2, %xmm3
    mulsd %xmm1, %xmm3
    addsd -192(%rbp), %xmm3
    movsd %xmm3, -296(%rbp)
    
    # F_R[2] = rho_R * u_R * v_R
    movsd %xmm2, %xmm3
    mulsd -176(%rbp), %xmm3
    movsd %xmm3, -304(%rbp)
    
    # F_R[3] = rho_R * u_R * w_R
    movsd %xmm2, %xmm3
    mulsd -184(%rbp), %xmm3
    movsd %xmm3, -312(%rbp)
    
    # F_R[4] = (E_R + p_R) * u_R
    movsd -168(%rbp), %xmm3
    mulsd %xmm3, %xmm3          # u_R^2
    movsd -176(%rbp), %xmm4
    mulsd %xmm4, %xmm4          # v_R^2
    addsd %xmm4, %xmm3
    movsd -184(%rbp), %xmm4
    mulsd %xmm4, %xmm4          # w_R^2
    addsd %xmm4, %xmm3
    movsd .LC_half(%rip), %xmm4
    mulsd %xmm4, %xmm3
    mulsd -160(%rbp), %xmm3
    addsd -208(%rbp), %xmm3
    addsd -192(%rbp), %xmm3
    mulsd -168(%rbp), %xmm3
    movsd %xmm3, -320(%rbp)
    
    # HLL formula component by component
    movsd -232(%rbp), %xmm0     # SL
    movsd -240(%rbp), %xmm1     # SR
    
    # denom = SR - SL
    movsd %xmm1, %xmm2
    subsd %xmm0, %xmm2
    movsd %xmm2, -328(%rbp)
    
    # For each flux component i
    mov $0, %rax
.L_hll_components:
    cmp $5, %rax
    jge .L_hll_done
    
    # flux[i] = (SR * F_L[i] - SL * F_R[i]) / (SR - SL)
    #           + SR * SL * (U_R[i] - U_L[i]) / (SR - SL)
    
    movsd -248(%rbp,%rax,8), %xmm2  # F_L[i]
    movsd -288(%rbp,%rax,8), %xmm3  # F_R[i]
    
    movsd -240(%rbp), %xmm4         # SR
    mulsd %xmm2, %xmm4             # SR * F_L[i]
    
    movsd -232(%rbp), %xmm5         # SL
    mulsd %xmm3, %xmm5             # SL * F_R[i]
    subsd %xmm5, %xmm4             # SR*F_L[i] - SL*F_R[i]
    
    # Add SR * SL * (U_R[i] - U_L[i])
    movsd -160(%rbp,%rax,8), %xmm6  # U_R[i]
    movsd -104(%rbp,%rax,8), %xmm7  # U_L[i]
    subsd %xmm7, %xmm6
    
    movsd -240(%rbp), %xmm5         # SR
    mulsd -232(%rbp), %xmm5         # SR * SL
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    
    divsd -328(%rbp), %xmm4
    mov %r10, %rcx
    imul $40, %rcx
    add %r13, %rcx
    movsd %xmm4, (%rcx,%rax,8)
    
    inc %rax
    jmp .L_hll_components
    
.L_hll_done:
    jmp .L_face_viscosity
    
.L_use_left_state:
    # Use left physical flux
    movsd -104(%rbp), %xmm0     # rho_L
    movsd -112(%rbp), %xmm1     # u_L
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2          # rho_L * u_L
    
    movsd %xmm2, 0(%r8)         # F[0]
    
    # F[1] = rho_L*u_L^2 + p_L
    movsd %xmm2, %xmm3
    mulsd %xmm1, %xmm3
    addsd -136(%rbp), %xmm3
    movsd %xmm3, 8(%r8)
    
    # F[2] = rho_L*u_L*v_L
    movsd %xmm2, %xmm3
    mulsd -120(%rbp), %xmm3
    movsd %xmm3, 16(%r8)
    
    # F[3] = rho_L*u_L*w_L
    movsd %xmm2, %xmm3
    mulsd -128(%rbp), %xmm3
    movsd %xmm3, 24(%r8)
    
    # F[4] = (E_L + p_L) * u_L
    movsd -112(%rbp), %xmm3
    mulsd %xmm3, %xmm3          # u_L^2
    movsd -120(%rbp), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    movsd -128(%rbp), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    movsd .LC_half(%rip), %xmm4
    mulsd %xmm4, %xmm3
    mulsd -104(%rbp), %xmm3
    addsd -152(%rbp), %xmm3
    addsd -136(%rbp), %xmm3
    mulsd -112(%rbp), %xmm3
    movsd %xmm3, 32(%r8)
    
    jmp .L_face_viscosity
    
.L_use_right_state:
    # Use right physical flux
    movsd -160(%rbp), %xmm0     # rho_R
    movsd -168(%rbp), %xmm1     # u_R
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2          # rho_R * u_R
    
    movsd %xmm2, 0(%r8)
    
    # F[1] = rho_R*u_R^2 + p_R
    movsd %xmm2, %xmm3
    mulsd %xmm1, %xmm3
    addsd -192(%rbp), %xmm3
    movsd %xmm3, 8(%r8)
    
    # F[2] = rho_R*u_R*v_R
    movsd %xmm2, %xmm3
    mulsd -176(%rbp), %xmm3
    movsd %xmm3, 16(%r8)
    
    # F[3] = rho_R*u_R*w_R
    movsd %xmm2, %xmm3
    mulsd -184(%rbp), %xmm3
    movsd %xmm3, 24(%r8)
    
    # F[4] = (E_R + p_R) * u_R
    movsd -168(%rbp), %xmm3
    mulsd %xmm3, %xmm3
    movsd -176(%rbp), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    movsd -184(%rbp), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    movsd .LC_half(%rip), %xmm4
    mulsd %xmm4, %xmm3
    mulsd -160(%rbp), %xmm3
    addsd -208(%rbp), %xmm3
    addsd -192(%rbp), %xmm3
    mulsd -168(%rbp), %xmm3
    movsd %xmm3, 32(%r8)
    
    jmp .L_face_viscosity
    
.L_zero_flux:
    # Set flux to zero
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%r8)
    movsd %xmm0, 8(%r8)
    movsd %xmm0, 16(%r8)
    movsd %xmm0, 24(%r8)
    movsd %xmm0, 32(%r8)
    
.L_face_viscosity:
    # Step 4: Add viscosity if cvisc > 0
    movsd -32(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .L_next_face
    
    # nu = cvisc * max(u_A - u_B, 0)
    movsd 8(%rbx), %xmm1        # u_A
    movsd 8(%rcx), %xmm2        # u_B
    movsd %xmm1, %xmm3
    subsd %xmm2, %xmm3
    maxsd %xmm1, %xmm3          # max(u_A - u_B, 0)
    mulsd %xmm0, %xmm3
    movsd %xmm3, -336(%rbp)     # nu
    
    # Add nu * (rho_A - rho_B)
    movsd 0(%rbx), %xmm1
    subsd 0(%rcx), %xmm1
    mulsd -336(%rbp), %xmm1
    addsd 0(%r8), %xmm1
    movsd %xmm1, 0(%r8)
    
    # Add nu * (rho_A*u_A - rho_B*u_B)
    movsd 0(%rbx), %xmm1
    mulsd 8(%rbx), %xmm1
    movsd 0(%rcx), %xmm2
    mulsd 8(%rcx), %xmm2
    subsd %xmm2, %xmm1
    mulsd -336(%rbp), %xmm1
    addsd 8(%r8), %xmm1
    movsd %xmm1, 8(%r8)
    
    # Add nu * (rho_A*v_A - rho_B*v_B)
    movsd 0(%rbx), %xmm1
    mulsd 16(%rbx), %xmm1
    movsd 0(%rcx), %xmm2
    mulsd 16(%rcx), %xmm2
    subsd %xmm2, %xmm1
    mulsd -336(%rbp), %xmm1
    addsd 16(%r8), %xmm1
    movsd %xmm1, 16(%r8)
    
    # Add nu * (rho_A*w_A - rho_B*w_B)
    movsd 0(%rbx), %xmm1
    mulsd 24(%rbx), %xmm1
    movsd 0(%rcx), %xmm2
    mulsd 24(%rcx), %xmm2
    subsd %xmm2, %xmm1
    mulsd -336(%rbp), %xmm1
    addsd 24(%r8), %xmm1
    movsd %xmm1, 24(%r8)
    
    # Energy component
    movsd 8(%rbx), %xmm1
    mulsd %xmm1, %xmm1          # u_A^2
    movsd 16(%rbx), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%rbx), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd .LC_half(%rip), %xmm2
    mulsd %xmm2, %xmm1
    mulsd 0(%rbx), %xmm1
    addsd 48(%rbx), %xmm1
    
    movsd 8(%rcx), %xmm2
    mulsd %xmm2, %xmm2
    movsd 16(%rcx), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    movsd 24(%rcx), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    movsd .LC_half(%rip), %xmm3
    mulsd %xmm3, %xmm2
    mulsd 0(%rcx), %xmm2
    addsd 48(%rcx), %xmm2
    
    subsd %xmm2, %xmm1
    mulsd -336(%rbp), %xmm1
    addsd 32(%r8), %xmm1
    movsd %xmm1, 32(%r8)
    
.L_next_face:
    inc %r10
    jmp .L_face_loop
    
.L_all_done:
    mov %rbp, %rsp
    pop %rbp
    ret

.section .rodata
.LC_abs_mask:
    .quad 0x7fffffffffffffff
.LC_1e99:
    .double 1e-99
.LC_0p85:
    .double 0.85
.LC_0p10:
    .double 0.10
.LC_0p75:
    .double 0.75
.LC_0p50:
    .double 0.50
.LC_one:
    .double 1.0
.LC_half:
    .double 0.5
