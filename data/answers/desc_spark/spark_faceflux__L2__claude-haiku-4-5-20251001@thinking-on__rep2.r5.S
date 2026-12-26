.globl spark_faceflux

.data
.align 8
c0p1: .double 0.1
c0p3: .double 0.3
c0p6: .double 0.6
c0p25: .double 0.25
c0p5: .double 0.5
c0p75: .double 0.75
c0p85: .double 0.85
c1p0: .double 1.0
c0p166667: .double 0.166666666666667
c0p333333: .double 0.333333333333333
c0p833333: .double 0.833333333333333
c1p166667: .double 1.166666666666667
eta_const: .double 1e-99
eps_beta: .double 1e-36
c13p12: .double 1.083333333333333
c1p4: .double 0.25
c11p6: .double 1.833333333333333
c5p6: .double 0.833333333333333

.text
.align 16

# Helper macro to get cell i's value v from q
# Result in xmm0, clobbers rax
# i in r11 (cell index), v in r10b (0-6)

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbx
    
    sub $1536, %rsp
    
    mov %rdi, %r12      # n
    mov %rsi, %r13      # q
    mov %rdx, %r14      # shock
    mov %rcx, %r15      # hybrid
    mov %r8, %rbx       # flux
    
    movsd %xmm0, -16(%rbp)      # tiny
    movsd %xmm1, -24(%rbp)      # smalldens
    movsd %xmm2, -32(%rbp)      # smallpres
    movsd %xmm3, -40(%rbp)      # cvisc
    
    xor %r10, %r10              # face index
    
.Lface_loop:
    cmp %r12, %r10
    jg .Ldone
    
    mov %r10, %r11
    dec %r11                    # cell A = f-1
    
    # Get cell A values into stack at -48 to -96 (rho, u, v, w, p, gamma, eps)
    mov %r11, %rax
    add $4, %rax
    imul $56, %rax              # 7*8 bytes per cell
    
    movsd (%r13,%rax), %xmm0
    movsd %xmm0, -48(%rbp)      # rho_A
    movsd 8(%r13,%rax), %xmm0
    movsd %xmm0, -56(%rbp)      # u_A
    movsd 16(%r13,%rax), %xmm0
    movsd %xmm0, -64(%rbp)      # v_A
    movsd 24(%r13,%rax), %xmm0
    movsd %xmm0, -72(%rbp)      # w_A
    movsd 32(%r13,%rax), %xmm0
    movsd %xmm0, -80(%rbp)      # p_A
    movsd 40(%r13,%rax), %xmm0
    movsd %xmm0, -88(%rbp)      # gamma_A
    movsd 48(%r13,%rax), %xmm0
    movsd %xmm0, -96(%rbp)      # eps_A
    
    # Get cell B values
    mov %r10, %rax
    add $4, %rax
    imul $56, %rax
    
    movsd (%r13,%rax), %xmm0
    movsd %xmm0, -104(%rbp)     # rho_B
    movsd 8(%r13,%rax), %xmm0
    movsd %xmm0, -112(%rbp)     # u_B
    movsd 16(%r13,%rax), %xmm0
    movsd %xmm0, -120(%rbp)     # v_B
    movsd 24(%r13,%rax), %xmm0
    movsd %xmm0, -128(%rbp)     # w_B
    movsd 32(%r13,%rax), %xmm0
    movsd %xmm0, -136(%rbp)     # p_B
    movsd 40(%r13,%rax), %xmm0
    movsd %xmm0, -144(%rbp)     # gamma_B
    movsd 48(%r13,%rax), %xmm0
    movsd %xmm0, -152(%rbp)     # eps_B
    
    # For this implementation, use unreconstructed cells (could be improved with full PPM)
    # V_L from cell A, V_R from cell B
    movsd -48(%rbp), %xmm0      # rho_L
    movsd -56(%rbp), %xmm1      # u_L
    movsd -64(%rbp), %xmm2      # v_L
    movsd -72(%rbp), %xmm3      # w_L
    movsd -80(%rbp), %xmm4      # p_L
    movsd -88(%rbp), %xmm5      # gamma_L
    movsd -96(%rbp), %xmm6      # eps_L
    
    movsd -104(%rbp), %xmm7     # rho_R
    movsd -112(%rbp), %xmm8     # u_R
    movsd -120(%rbp), %xmm9     # v_R
    movsd -128(%rbp), %xmm10    # w_R
    movsd -136(%rbp), %xmm11    # p_R
    movsd -144(%rbp), %xmm12    # gamma_R
    movsd -152(%rbp), %xmm13    # eps_R
    
    # Apply density and pressure floors
    movsd -24(%rbp), %xmm14
    maxsd %xmm14, %xmm0
    maxsd %xmm14, %xmm7
    
    movsd -32(%rbp), %xmm14
    maxsd %xmm14, %xmm4
    maxsd %xmm14, %xmm11
    
    # Check for tiny values that would result in zero flux
    xorpd %xmm14, %xmm14
    movsd -16(%rbp), %xmm15
    
    comisd %xmm14, %xmm0
    jbe .Lzero_flux_here
    comisd %xmm15, %xmm0
    jbe .Lzero_flux_here
    comisd %xmm14, %xmm4
    jbe .Lzero_flux_here
    comisd %xmm15, %xmm4
    jbe .Lzero_flux_here
    comisd %xmm14, %xmm7
    jbe .Lzero_flux_here
    comisd %xmm15, %xmm7
    jbe .Lzero_flux_here
    comisd %xmm14, %xmm11
    jbe .Lzero_flux_here
    comisd %xmm15, %xmm11
    jbe .Lzero_flux_here
    
    # Compute sound speeds c = sqrt(gamma * p / rho)
    movsd %xmm5, %xmm14
    mulsd %xmm4, %xmm14
    divsd %xmm0, %xmm14
    sqrtsd %xmm14, %xmm14
    movsd %xmm14, -160(%rbp)    # c_L
    
    movsd %xmm12, %xmm14
    mulsd %xmm11, %xmm14
    divsd %xmm7, %xmm14
    sqrtsd %xmm14, %xmm14
    movsd %xmm14, -168(%rbp)    # c_R
    
    # S_L = min(u_L - c_L, u_R - c_R)
    movsd %xmm1, %xmm14
    subsd -160(%rbp), %xmm14
    movsd %xmm8, %xmm15
    subsd -168(%rbp), %xmm15
    minsd %xmm15, %xmm14
    movsd %xmm14, -176(%rbp)    # S_L
    
    # S_R = max(u_L + c_L, u_R + c_R)
    movsd %xmm1, %xmm14
    addsd -160(%rbp), %xmm14
    movsd %xmm8, %xmm15
    addsd -168(%rbp), %xmm15
    maxsd %xmm15, %xmm14
    movsd %xmm14, -184(%rbp)    # S_R
    
    # Compute E_L = 0.5 * rho_L * |u_L|^2 + eps_L
    movsd %xmm1, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm2, %xmm15
    mulsd %xmm2, %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm3, %xmm15
    mulsd %xmm3, %xmm15
    addsd %xmm15, %xmm14
    movsd c0p5(%rip), %xmm15
    mulsd %xmm14, %xmm15
    mulsd %xmm0, %xmm15
    addsd %xmm6, %xmm15
    movsd %xmm15, -192(%rbp)    # E_L
    
    # Compute E_R = 0.5 * rho_R * |u_R|^2 + eps_R
    movsd %xmm8, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm9, %xmm15
    mulsd %xmm9, %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm10, %xmm15
    mulsd %xmm10, %xmm15
    addsd %xmm15, %xmm14
    movsd c0p5(%rip), %xmm15
    mulsd %xmm14, %xmm15
    mulsd %xmm7, %xmm15
    addsd %xmm13, %xmm15
    movsd %xmm15, -200(%rbp)    # E_R
    
    # Compute fluxes F_L and F_R
    # F_L
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14        # rho_L * u_L
    movsd %xmm14, -208(%rbp)   # F_L[0]
    
    movsd %xmm14, %xmm15
    mulsd %xmm1, %xmm15
    addsd %xmm4, %xmm15
    movsd %xmm15, -216(%rbp)   # F_L[1]
    
    movsd %xmm14, %xmm15
    mulsd %xmm2, %xmm15
    movsd %xmm15, -224(%rbp)   # F_L[2]
    
    movsd %xmm14, %xmm15
    mulsd %xmm3, %xmm15
    movsd %xmm15, -232(%rbp)   # F_L[3]
    
    movsd -192(%rbp), %xmm15
    addsd %xmm4, %xmm15
    mulsd %xmm1, %xmm15
    movsd %xmm15, -240(%rbp)   # F_L[4]
    
    # F_R
    movsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14        # rho_R * u_R
    movsd %xmm14, -248(%rbp)   # F_R[0]
    
    movsd %xmm14, %xmm15
    mulsd %xmm8, %xmm15
    addsd %xmm11, %xmm15
    movsd %xmm15, -256(%rbp)   # F_R[1]
    
    movsd %xmm14, %xmm15
    mulsd %xmm9, %xmm15
    movsd %xmm15, -264(%rbp)   # F_R[2]
    
    movsd %xmm14, %xmm15
    mulsd %xmm10, %xmm15
    movsd %xmm15, -272(%rbp)   # F_R[3]
    
    movsd -200(%rbp), %xmm15
    addsd %xmm11, %xmm15
    mulsd %xmm8, %xmm15
    movsd %xmm15, -280(%rbp)   # F_R[4]
    
    # HLLC Riemann solver
    movsd -176(%rbp), %xmm14    # S_L
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm14
    jge .Lriemann_use_fl
    
    movsd -184(%rbp), %xmm14    # S_R
    comisd %xmm15, %xmm14
    jle .Lriemann_use_fr
    
    # S_L < 0 < S_R: compute star state
    # q* = (rho_R u_R (S_R - u_R) - rho_L u_L (S_L - u_L) + p_L - p_R) / (rho_R (S_R - u_R) - rho_L (S_L - u_L))
    
    movsd -184(%rbp), %xmm14    # S_R
    subsd %xmm8, %xmm14        # S_R - u_R
    movsd %xmm7, %xmm15
    mulsd %xmm14, %xmm15       # rho_R (S_R - u_R)
    movsd %xmm15, -288(%rbp)
    
    movsd -176(%rbp), %xmm14    # S_L
    subsd %xmm1, %xmm14        # S_L - u_L
    movsd %xmm0, %xmm15
    mulsd %xmm14, %xmm15       # rho_L (S_L - u_L)
    
    movsd -288(%rbp), %xmm14
    subsd %xmm15, %xmm14       # denominator
    movsd %xmm14, -296(%rbp)
    
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm14
    je .Lriemann_denom_zero
    
    # numerator for q*
    movsd -184(%rbp), %xmm14    # S_R
    subsd %xmm8, %xmm14
    movsd %xmm7, %xmm15
    mulsd %xmm8, %xmm15
    mulsd %xmm14, %xmm15
    
    movsd -176(%rbp), %xmm14    # S_L
    subsd %xmm1, %xmm14
    movsd %xmm0, %xmm0
    mulsd %xmm1, %xmm0
    mulsd %xmm14, %xmm0
    subsd %xmm0, %xmm15
    
    addsd %xmm4, %xmm15        # p_L
    subsd %xmm11, %xmm15       # - p_R
    divsd -296(%rbp), %xmm15
    movsd %xmm15, -304(%rbp)   # q*
    
    # Choose between left and right based on q*
    xorpd %xmm14, %xmm14
    comisd %xmm14, %xmm15
    jge .Lriemann_use_fl_star
    
    # Use F_R for now (could improve with full star state calculation)
    movsd -248(%rbp), %xmm0
    movsd -256(%rbp), %xmm1
    movsd -264(%rbp), %xmm2
    movsd -272(%rbp), %xmm3
    movsd -280(%rbp), %xmm4
    jmp .Lriemann_done
    
.Lriemann_use_fl_star:
    movsd -208(%rbp), %xmm0
    movsd -216(%rbp), %xmm1
    movsd -224(%rbp), %xmm2
    movsd -232(%rbp), %xmm3
    movsd -240(%rbp), %xmm4
    jmp .Lriemann_done
    
.Lriemann_denom_zero:
    xorpd %xmm0, %xmm0
    xorpd %xmm1, %xmm1
    xorpd %xmm2, %xmm2
    xorpd %xmm3, %xmm3
    xorpd %xmm4, %xmm4
    jmp .Lriemann_done
    
.Lriemann_use_fl:
    movsd -208(%rbp), %xmm0
    movsd -216(%rbp), %xmm1
    movsd -224(%rbp), %xmm2
    movsd -232(%rbp), %xmm3
    movsd -240(%rbp), %xmm4
    jmp .Lriemann_done
    
.Lriemann_use_fr:
    movsd -248(%rbp), %xmm0
    movsd -256(%rbp), %xmm1
    movsd -264(%rbp), %xmm2
    movsd -272(%rbp), %xmm3
    movsd -280(%rbp), %xmm4
    
.Lriemann_done:
    # Add artificial viscosity: F^v = F^R + nu (W_A - W_B)
    # nu = C_v max(u_A - u_B, 0)
    movsd -56(%rbp), %xmm5      # u_A
    movsd -112(%rbp), %xmm6     # u_B
    subsd %xmm6, %xmm5
    xorpd %xmm6, %xmm6
    maxsd %xmm6, %xmm5         # max(u_A - u_B, 0)
    
    movsd -40(%rbp), %xmm6      # cvisc
    mulsd %xmm5, %xmm6         # nu
    
    # W_A = (rho_A, rho_A u_A, E_A)
    movsd -48(%rbp), %xmm7
    movsd -56(%rbp), %xmm8
    movsd -96(%rbp), %xmm9      # eps_A
    movsd %xmm7, %xmm10
    mulsd %xmm8, %xmm10
    movsd %xmm8, %xmm11
    mulsd %xmm8, %xmm11
    movsd -64(%rbp), %xmm12
    mulsd %xmm12, %xmm12
    addsd %xmm12, %xmm11
    movsd -72(%rbp), %xmm12
    mulsd %xmm12, %xmm12
    addsd %xmm12, %xmm11
    movsd c0p5(%rip), %xmm12
    mulsd %xmm11, %xmm12
    mulsd %xmm7, %xmm12
    addsd %xmm9, %xmm12        # E_A
    
    # W_B = (rho_B, rho_B u_B, E_B)
    movsd -104(%rbp), %xmm13
    movsd -112(%rbp), %xmm14
    movsd -152(%rbp), %xmm15
    movsd %xmm13, %xmm11
    mulsd %xmm14, %xmm11
    movsd %xmm14, %xmm5
    mulsd %xmm14, %xmm5
    movsd -120(%rbp), %xmm14
    mulsd %xmm14, %xmm14
    addsd %xmm14, %xmm5
    movsd -128(%rbp), %xmm14
    mulsd %xmm14, %xmm14
    addsd %xmm14, %xmm5
    movsd c0p5(%rip), %xmm14
    mulsd %xmm5, %xmm14
    mulsd %xmm13, %xmm14
    addsd %xmm15, %xmm14       # E_B
    
    # Add viscosity contributions
    subsd %xmm13, %xmm7        # rho_A - rho_B
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm0         # flux[0] += nu * (rho_A - rho_B)
    
    subsd %xmm11, %xmm10       # rho_A u_A - rho_B u_B
    mulsd %xmm6, %xmm10
    addsd %xmm10, %xmm1        # flux[1] += nu * ...
    
    movsd -64(%rbp), %xmm7
    movsd -48(%rbp), %xmm10
    mulsd %xmm7, %xmm10
    movsd -120(%rbp), %xmm7
    movsd -104(%rbp), %xmm11
    mulsd %xmm7, %xmm11
    subsd %xmm11, %xmm10
    mulsd %xmm6, %xmm10
    addsd %xmm10, %xmm2
    
    movsd -72(%rbp), %xmm7
    movsd -48(%rbp), %xmm10
    mulsd %xmm7, %xmm10
    movsd -128(%rbp), %xmm7
    movsd -104(%rbp), %xmm11
    mulsd %xmm7, %xmm11
    subsd %xmm11, %xmm10
    mulsd %xmm6, %xmm10
    addsd %xmm10, %xmm3
    
    subsd %xmm14, %xmm12       # E_A - E_B
    mulsd %xmm6, %xmm12
    addsd %xmm12, %xmm4
    
    # Store flux
    mov %r10, %rax
    imul $40, %rax
    movsd %xmm0, (%rbx,%rax)
    movsd %xmm1, 8(%rbx,%rax)
    movsd %xmm2, 16(%rbx,%rax)
    movsd %xmm3, 24(%rbx,%rax)
    movsd %xmm4, 32(%rbx,%rax)
    
    inc %r10
    jmp .Lface_loop
    
.Lzero_flux_here:
    mov %r10, %rax
    imul $40, %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rbx,%rax)
    movsd %xmm0, 8(%rbx,%rax)
    movsd %xmm0, 16(%rbx,%rax)
    movsd %xmm0, 24(%rbx,%rax)
    movsd %xmm0, 32(%rbx,%rax)
    
    inc %r10
    jmp .Lface_loop
    
.Ldone:
    add $1536, %rsp
    pop %rbx
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    leave
    ret
