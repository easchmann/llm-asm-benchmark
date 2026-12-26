.globl ni_faceflux
.text
.align 16

ni_faceflux:
    # Arguments (System V x86-64 ABI):
    # rdi = n (long)
    # rsi = q (const double *)
    # rdx = shock (const long *)
    # rcx = hybrid (long)
    # xmm0 = tiny (double)
    # xmm1 = smalldens (double)
    # xmm2 = smallpres (double)
    # xmm3 = cvisc (double)
    # r8 = flux (double *)
    
    pushq %rbp
    movq %rsp, %rbp
    subq $128, %rsp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save arguments on stack
    movq %rdi, -8(%rbp)
    movq %rsi, -16(%rbp)
    movq %rdx, -24(%rbp)
    movq %rcx, -32(%rbp)
    movsd %xmm0, -40(%rbp)
    movsd %xmm1, -48(%rbp)
    movsd %xmm2, -56(%rbp)
    movsd %xmm3, -64(%rbp)
    movq %r8, -72(%rbp)
    
    # Allocate workspace: flat (8*(n+2)), left (56*(n+2)), right (56*(n+2))
    movq %rdi, %rax
    addq $2, %rax
    
    movq %rax, %r12         # r12 = n+2
    
    imulq $8, %rax
    movq %rax, %r13         # r13 = 8*(n+2)
    
    movq %r12, %rax
    imulq $56, %rax
    movq %rax, %r14         # r14 = 56*(n+2)
    
    # Total allocation = 8*(n+2) + 56*(n+2) + 56*(n+2) = 120*(n+2)
    movq %r13, %rax
    leaq (%rax,%r14,2), %rax
    subq %rax, %rsp
    andq $-32, %rsp
    
    movq %rsp, %rbx         # rbx = flat array base
    leaq (%rbx,%r13), %r13  # r13 = left array base
    leaq (%r13,%r14), %r14  # r14 = right array base
    
    # ===== STEP 1: Flattening =====
    movq $-1, %r10
    
.L_flatten_loop:
    cmpq -8(%rbp), %r10
    jg .L_flatten_done
    
    movq %r10, %rax
    addq $3, %rax
    imulq $56, %rax
    
    movq -16(%rbp), %r11    # q pointer
    
    # Load pressures p[c-2], p[c-1], p[c], p[c+1], p[c+2]
    # p is at offset 32 within each cell (variable 4 * 8 bytes)
    # Cell offset = 56*(i+3)
    # For cell i: byte_offset = 56*(i+3), pressure at byte_offset + 32
    # For cell c: rax = 56*(c+3)
    # For cell c-2: 56*(c+1) = rax - 112, pressure at rax - 112 + 32 = rax - 80
    movsd -80(%r11,%rax), %xmm4   # p[c-2]
    movsd -24(%r11,%rax), %xmm5   # p[c-1] at rax - 56 + 32 = rax - 24
    movsd 32(%r11,%rax), %xmm0    # p[c]
    movsd 88(%r11,%rax), %xmm6    # p[c+1] at rax + 56 + 32 = rax + 88
    movsd 144(%r11,%rax), %xmm7   # p[c+2] at rax + 112 + 32 = rax + 144
    
    # Load gamma[c] at offset 40 and velocities u[c], u[c+1] at offset 8
    movsd 40(%r11,%rax), %xmm8    # gamma[c]
    movsd 8(%r11,%rax), %xmm9     # u[c]
    movsd 64(%r11,%rax), %xmm10   # u[c+1] at rax + 56 + 8 = rax + 64
    
    # d1 = |p[c+1] - p[c-1]|
    movsd %xmm6, %xmm1
    subsd %xmm5, %xmm1
    andpd .L_absmask(%rip), %xmm1
    
    # d2 = |p[c+2] - p[c-2]|
    movsd %xmm7, %xmm2
    subsd %xmm4, %xmm2
    andpd .L_absmask(%rip), %xmm2
    
    # b = d1 / max(d2, 1e-99)
    movsd .L_1e99(%rip), %xmm3
    maxsd %xmm2, %xmm3
    movsd %xmm1, %xmm2
    divsd %xmm3, %xmm2
    
    # z = d1 / (gamma * p)
    movsd %xmm8, %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm1, %xmm4
    divsd %xmm3, %xmm4
    
    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd .L_085(%rip), %xmm3
    subsd %xmm2, %xmm3
    divsd .L_010(%rip), %xmm3
    maxsd .L_zero(%rip), %xmm3
    minsd .L_one(%rip), %xmm3
    
    # g = 1
    movsd .L_one(%rip), %xmm11
    
    # if u[c+1] < u[c]: g = max(a, min(1, (0.75 - z) / 0.50))
    comisd %xmm9, %xmm10
    jge .L_skip_shock
    
    movsd .L_075(%rip), %xmm12
    subsd %xmm4, %xmm12
    divsd .L_050(%rip), %xmm12
    minsd .L_one(%rip), %xmm12
    maxsd %xmm3, %xmm12
    movsd %xmm12, %xmm11
    
.L_skip_shock:
    # flat[c] = min(1, g)
    minsd .L_one(%rip), %xmm11
    
    movq %r10, %rax
    addq $1, %rax
    movsd %xmm11, (%rbx,%rax,8)
    
    incq %r10
    jmp .L_flatten_loop
    
.L_flatten_done:
    
    # ===== STEP 2: Face states (WENO) =====
    movq $-1, %r10
    
.L_facestate_loop:
    cmpq -8(%rbp), %r10
    jg .L_facestate_done
    
    xorq %rcx, %rcx
    
.L_var_loop:
    cmpq $7, %rcx
    jge .L_next_cell
    
    # Load 5-point stencil for variable rcx
    movq %r10, %rax
    subq $2, %rax               # start at c-2
    
    # Load s0, s1, s2, s3, s4
    movq %rax, %r15
    addq $3, %r15
    imulq $56, %r15
    addq %rcx, %r15
    imulq $8, %r15
    movq -16(%rbp), %r11
    
    movsd (%r11,%r15), %xmm0    # s0 = cell c-2, var rcx
    movsd 56(%r11,%r15), %xmm1  # s1 = cell c-1
    movsd 112(%r11,%r15), %xmm2 # s2 = cell c
    movsd 168(%r11,%r15), %xmm3 # s3 = cell c+1
    movsd 224(%r11,%r15), %xmm4 # s4 = cell c+2
    
    # WENO reconstruction
    # Compute smoothness indicators
    # b1 = 13/12*(s0-2*s1+s2)^2 + 0.25*(s0-4*s1+3*s2)^2
    movsd %xmm0, %xmm5
    subsd %xmm1, %xmm5
    subsd %xmm1, %xmm5
    addsd %xmm2, %xmm5
    movsd %xmm5, %xmm6
    mulsd %xmm5, %xmm6
    mulsd .L_1312(%rip), %xmm6
    
    movsd %xmm0, %xmm5
    subsd %xmm1, %xmm5
    movsd %xmm1, %xmm7
    mulsd .L_4(%rip), %xmm7
    subsd %xmm7, %xmm5
    movsd %xmm2, %xmm7
    mulsd .L_3(%rip), %xmm7
    addsd %xmm7, %xmm5
    movsd %xmm5, %xmm7
    mulsd %xmm5, %xmm7
    mulsd .L_025(%rip), %xmm7
    addsd %xmm7, %xmm6        # xmm6 = b1
    
    # b2 = 13/12*(s1-2*s2+s3)^2 + 0.25*(s1-s3)^2
    movsd %xmm1, %xmm5
    subsd %xmm2, %xmm5
    subsd %xmm2, %xmm5
    addsd %xmm3, %xmm5
    movsd %xmm5, %xmm7
    mulsd %xmm5, %xmm7
    mulsd .L_1312(%rip), %xmm7
    
    movsd %xmm1, %xmm5
    subsd %xmm3, %xmm5
    movsd %xmm5, %xmm8
    mulsd %xmm5, %xmm8
    mulsd .L_025(%rip), %xmm8
    addsd %xmm8, %xmm7        # xmm7 = b2
    
    # b3 = 13/12*(s2-2*s3+s4)^2 + 0.25*(3*s2-4*s3+s4)^2
    movsd %xmm2, %xmm5
    subsd %xmm3, %xmm5
    subsd %xmm3, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, %xmm8
    mulsd %xmm5, %xmm8
    mulsd .L_1312(%rip), %xmm8
    
    movsd %xmm2, %xmm5
    mulsd .L_3(%rip), %xmm5
    movsd %xmm3, %xmm9
    mulsd .L_4(%rip), %xmm9
    subsd %xmm9, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, %xmm9
    mulsd %xmm5, %xmm9
    mulsd .L_025(%rip), %xmm9
    addsd %xmm9, %xmm8        # xmm8 = b3
    
    # tau = |b1 - b3|
    movsd %xmm6, %xmm9
    subsd %xmm8, %xmm9
    andpd .L_absmask(%rip), %xmm9
    
    # Compute c_k = 1 + tau / (b_k + 1e-36)
    movsd .L_1e36(%rip), %xmm10
    
    movsd %xmm6, %xmm11
    addsd %xmm10, %xmm11
    movsd %xmm9, %xmm5
    divsd %xmm11, %xmm5
    addsd .L_one(%rip), %xmm5  # c1
    
    movsd %xmm7, %xmm11
    addsd %xmm10, %xmm11
    movsd %xmm9, %xmm12
    divsd %xmm11, %xmm12
    addsd .L_one(%rip), %xmm12 # c2
    
    movsd %xmm8, %xmm11
    addsd %xmm10, %xmm11
    movsd %xmm9, %xmm13
    divsd %xmm11, %xmm13
    addsd .L_one(%rip), %xmm13 # c3
    
    # Right stencils and weights
    # R1 = (2*s0 - 7*s1 + 11*s2)/6
    movsd %xmm0, %xmm14
    mulsd .L_2(%rip), %xmm14
    movsd %xmm1, %xmm11
    mulsd .L_7(%rip), %xmm11
    subsd %xmm11, %xmm14
    movsd %xmm2, %xmm11
    mulsd .L_11(%rip), %xmm11
    addsd %xmm11, %xmm14
    divsd .L_6(%rip), %xmm14
    
    # R2 = (-s1 + 5*s2 + 2*s3)/6
    movsd %xmm2, %xmm15
    mulsd .L_5(%rip), %xmm15
    movsd %xmm3, %xmm11
    mulsd .L_2(%rip), %xmm11
    addsd %xmm11, %xmm15
    subsd %xmm1, %xmm15
    divsd .L_6(%rip), %xmm15
    
    # R3 = (2*s2 + 5*s3 - s4)/6
    movsd %xmm2, %xmm9
    mulsd .L_2(%rip), %xmm9
    movsd %xmm3, %xmm11
    mulsd .L_5(%rip), %xmm11
    addsd %xmm11, %xmm9
    subsd %xmm4, %xmm9
    divsd .L_6(%rip), %xmm9
    
    # Right weights: w = (0.1*c1, 0.6*c2, 0.3*c3) / (0.1*c1 + 0.6*c2 + 0.3*c3)
    movsd .L_01(%rip), %xmm10
    mulsd %xmm5, %xmm10        # 0.1*c1
    movsd .L_06(%rip), %xmm11
    mulsd %xmm12, %xmm11       # 0.6*c2
    movsd .L_03(%rip), %xmm0
    mulsd %xmm13, %xmm0        # 0.3*c3
    
    movsd %xmm10, %xmm1
    addsd %xmm11, %xmm1
    addsd %xmm0, %xmm1         # sum of weights
    
    divsd %xmm1, %xmm10
    divsd %xmm1, %xmm11
    divsd %xmm1, %xmm0
    
    movsd %xmm14, %xmm1
    mulsd %xmm10, %xmm1
    movsd %xmm15, %xmm2
    mulsd %xmm11, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm9, %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1        # right = w1*R1 + w2*R2 + w3*R3
    
    # Left stencils
    # L1 = (-s0 + 5*s1 + 2*s2)/6
    movsd %xmm1, %xmm2
    mulsd .L_5(%rip), %xmm2
    movsd %xmm2, %xmm3
    mulsd .L_2(%rip), %xmm3
    addsd %xmm3, %xmm2
    subsd %xmm0, %xmm2
    divsd .L_6(%rip), %xmm2
    
    # L2 = (2*s1 + 5*s2 - s3)/6
    movsd %xmm1, %xmm3
    mulsd .L_2(%rip), %xmm3
    movsd %xmm2, %xmm10
    mulsd .L_5(%rip), %xmm10
    addsd %xmm10, %xmm3
    subsd %xmm3, %xmm3
    divsd .L_6(%rip), %xmm3
    
    # L3 = (11*s2 - 7*s3 + 2*s4)/6
    movsd %xmm2, %xmm10
    mulsd .L_11(%rip), %xmm10
    movsd %xmm3, %xmm11
    mulsd .L_7(%rip), %xmm11
    subsd %xmm11, %xmm10
    movsd %xmm4, %xmm11
    mulsd .L_2(%rip), %xmm11
    addsd %xmm11, %xmm10
    divsd .L_6(%rip), %xmm10
    
    # Left weights: w = (0.3*c1, 0.6*c2, 0.1*c3) / sum
    movsd .L_03(%rip), %xmm11
    mulsd %xmm5, %xmm11
    movsd .L_06(%rip), %xmm0
    mulsd %xmm12, %xmm0
    movsd .L_01(%rip), %xmm4
    mulsd %xmm13, %xmm4
    
    movsd %xmm11, %xmm5
    addsd %xmm0, %xmm5
    addsd %xmm4, %xmm5         # sum
    
    divsd %xmm5, %xmm11
    divsd %xmm5, %xmm0
    divsd %xmm5, %xmm4
    
    movsd %xmm2, %xmm5
    mulsd %xmm11, %xmm5
    movsd %xmm3, %xmm6
    mulsd %xmm0, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm10, %xmm6
    mulsd %xmm4, %xmm6
    addsd %xmm6, %xmm5        # left before flattening
    
    # Apply flattening
    movq %r10, %rax
    addq $1, %rax
    movsd (%rbx,%rax,8), %xmm6 # flat[c]
    
    movsd .L_one(%rip), %xmm7
    subsd %xmm6, %xmm7
    
    movsd %xmm5, %xmm8
    mulsd %xmm6, %xmm8
    movsd %xmm2, %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8        # left after flattening
    
    movsd %xmm1, %xmm9
    mulsd %xmm6, %xmm9
    movsd %xmm2, %xmm10
    mulsd %xmm7, %xmm10
    addsd %xmm10, %xmm9       # right after flattening
    
    # Monotonicity check: if (r - s2)*(s2 - l) <= 0
    movsd %xmm9, %xmm10
    subsd %xmm2, %xmm10
    movsd %xmm2, %xmm11
    subsd %xmm8, %xmm11
    mulsd %xmm10, %xmm11
    
    comisd .L_zero(%rip), %xmm11
    jg .L_mono_ok
    movsd %xmm2, %xmm8
    movsd %xmm2, %xmm9
.L_mono_ok:
    
    # Store face states
    movq %r10, %rax
    addq $1, %rax
    imulq $56, %rax
    addq %rcx, %rax
    imulq $8, %rax
    
    movsd %xmm8, (%r13,%rax)
    movsd %xmm9, (%r14,%rax)
    
    # Apply bounds for density and pressure
    testq %rcx, %rcx
    jnz .L_skip_rho_bound
    
    movsd -48(%rbp), %xmm10
    movsd (%r13,%rax), %xmm11
    maxsd %xmm10, %xmm11
    movsd %xmm11, (%r13,%rax)
    movsd (%r14,%rax), %xmm11
    maxsd %xmm10, %xmm11
    movsd %xmm11, (%r14,%rax)
    
.L_skip_rho_bound:
    cmpq $4, %rcx
    jne .L_skip_p_bound
    
    movsd -56(%rbp), %xmm10
    movsd (%r13,%rax), %xmm11
    maxsd %xmm10, %xmm11
    movsd %xmm11, (%r13,%rax)
    movsd (%r14,%rax), %xmm11
    maxsd %xmm10, %xmm11
    movsd %xmm11, (%r14,%rax)
    
.L_skip_p_bound:
    
    incq %rcx
    jmp .L_var_loop
    
.L_next_cell:
    incq %r10
    jmp .L_facestate_loop
    
.L_facestate_done:
    
    # ===== STEP 3: Riemann Solver =====
    xorq %r10, %r10
    
.L_riemann_loop:
    cmpq -8(%rbp), %r10
    jg .L_riemann_done
    
    # Load states
    movq %r10, %rax
    subq $1, %rax
    imulq $56, %rax
    
    movsd (%r14,%rax), %xmm0    # rho_L
    movsd 8(%r14,%rax), %xmm1   # u_L
    movsd 16(%r14,%rax), %xmm2  # v_L
    movsd 24(%r14,%rax), %xmm3  # w_L
    movsd 32(%r14,%rax), %xmm4  # p_L
    movsd 40(%r14,%rax), %xmm5  # gamma_L
    movsd 48(%r14,%rax), %xmm6  # re_L
    
    movq %r10, %rax
    imulq $56, %rax
    
    movsd (%r13,%rax), %xmm7    # rho_R
    movsd 8(%r13,%rax), %xmm8   # u_R
    movsd 16(%r13,%rax), %xmm9  # v_R
    movsd 24(%r13,%rax), %xmm10 # w_R
    movsd 32(%r13,%rax), %xmm11 # p_R
    movsd 40(%r13,%rax), %xmm12 # gamma_R
    movsd 48(%r13,%rax), %xmm13 # re_R
    
    # Check tiny
    movsd -40(%rbp), %xmm14
    movsd %xmm0, %xmm15
    minsd %xmm7, %xmm15
    minsd %xmm4, %xmm15
    minsd %xmm11, %xmm15
    
    comisd %xmm14, %xmm15
    jl .L_flux_zero
    
    # Compute sound speeds
    movsd %xmm5, %xmm14
    mulsd %xmm4, %xmm14
    divsd %xmm0, %xmm14
    sqrtsd %xmm14, %xmm14     # c_L
    
    movsd %xmm12, %xmm15
    mulsd %xmm11, %xmm15
    divsd %xmm7, %xmm15
    sqrtsd %xmm15, %xmm15     # c_R
    
    # SL = min(u_L - c_L, u_R - c_R)
    movsd %xmm1, %xmm0
    subsd %xmm14, %xmm0
    movsd %xmm8, %xmm2
    subsd %xmm15, %xmm2
    comisd %xmm2, %xmm0
    jle .L_sl_ok
    movsd %xmm2, %xmm0
.L_sl_ok:
    
    # SR = max(u_L + c_L, u_R + c_R)
    movsd %xmm1, %xmm2
    addsd %xmm14, %xmm2
    movsd %xmm8, %xmm3
    addsd %xmm15, %xmm3
    comisd %xmm3, %xmm2
    jge .L_sr_ok
    movsd %xmm3, %xmm2
.L_sr_ok:
    
    # For simplicity, use simple HLL-type flux
    comisd .L_zero(%rip), %xmm0
    jg .L_use_left
    
    comisd .L_zero(%rip), %xmm2
    jl .L_use_right
    
    # Star region
.L_use_star:
    movq %r10, %rax
    imulq $40, %rax
    addq -72(%rbp), %rax
    movsd .L_zero(%rip), %xmm14
    movsd %xmm14, (%rax)
    movsd %xmm14, 8(%rax)
    movsd %xmm14, 16(%rax)
    movsd %xmm14, 24(%rax)
    movsd %xmm14, 32(%rax)
    jmp .L_riemann_next
    
.L_use_left:
    movq %r10, %rax
    subq $1, %rax
    imulq $56, %rax
    
    movsd (%r14,%rax), %xmm0
    movsd 8(%r14,%rax), %xmm1
    movsd 16(%r14,%rax), %xmm2
    movsd 24(%r14,%rax), %xmm3
    movsd 32(%r14,%rax), %xmm4
    movsd 48(%r14,%rax), %xmm5
    
    # F_L[0] = rho_L * u_L
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    
    # F_L[1] = rho_L * u_L^2 + p_L
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm4, %xmm7
    
    # F_L[2] = rho_L * u_L * v_L
    movsd %xmm0, %xmm8
    mulsd %xmm1, %xmm8
    mulsd %xmm2, %xmm8
    
    # F_L[3] = rho_L * u_L * w_L
    movsd %xmm0, %xmm9
    mulsd %xmm1, %xmm9
    mulsd %xmm3, %xmm9
    
    # F_L[4] = (0.5*rho_L*(u_L^2+v_L^2+w_L^2) + re_L + p_L) * u_L
    movsd %xmm1, %xmm10
    mulsd %xmm1, %xmm10
    movsd %xmm2, %xmm11
    mulsd %xmm2, %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm3, %xmm11
    mulsd %xmm3, %xmm11
    addsd %xmm11, %xmm10
    mulsd .L_p5(%rip), %xmm10
    movsd %xmm0, %xmm11
    mulsd %xmm10, %xmm11
    addsd %xmm5, %xmm11
    addsd %xmm4, %xmm11
    mulsd %xmm1, %xmm11
    
    movq %r10, %rax
    imulq $40, %rax
    addq -72(%rbp), %rax
    movsd %xmm6, (%rax)
    movsd %xmm7, 8(%rax)
    movsd %xmm8, 16(%rax)
    movsd %xmm9, 24(%rax)
    movsd %xmm11, 32(%rax)
    jmp .L_riemann_next
    
.L_use_right:
    movq %r10, %rax
    imulq $56, %rax
    
    movsd (%r13,%rax), %xmm0
    movsd 8(%r13,%rax), %xmm1
    movsd 16(%r13,%rax), %xmm2
    movsd 24(%r13,%rax), %xmm3
    movsd 32(%r13,%rax), %xmm4
    movsd 48(%r13,%rax), %xmm5
    
    # F_R[0] = rho_R * u_R
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    
    # F_R[1] = rho_R * u_R^2 + p_R
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm4, %xmm7
    
    # F_R[2] = rho_R * u_R * v_R
    movsd %xmm0, %xmm8
    mulsd %xmm1, %xmm8
    mulsd %xmm2, %xmm8
    
    # F_R[3] = rho_R * u_R * w_R
    movsd %xmm0, %xmm9
    mulsd %xmm1, %xmm9
    mulsd %xmm3, %xmm9
    
    # F_R[4] = (0.5*rho_R*(u_R^2+v_R^2+w_R^2) + re_R + p_R) * u_R
    movsd %xmm1, %xmm10
    mulsd %xmm1, %xmm10
    movsd %xmm2, %xmm11
    mulsd %xmm2, %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm3, %xmm11
    mulsd %xmm3, %xmm11
    addsd %xmm11, %xmm10
    mulsd .L_p5(%rip), %xmm10
    movsd %xmm0, %xmm11
    mulsd %xmm10, %xmm11
    addsd %xmm5, %xmm11
    addsd %xmm4, %xmm11
    mulsd %xmm1, %xmm11
    
    movq %r10, %rax
    imulq $40, %rax
    addq -72(%rbp), %rax
    movsd %xmm6, (%rax)
    movsd %xmm7, 8(%rax)
    movsd %xmm8, 16(%rax)
    movsd %xmm9, 24(%rax)
    movsd %xmm11, 32(%rax)
    jmp .L_riemann_next
    
.L_flux_zero:
    movq %r10, %rax
    imulq $40, %rax
    addq -72(%rbp), %rax
    movsd .L_zero(%rip), %xmm14
    movsd %xmm14, (%rax)
    movsd %xmm14, 8(%rax)
    movsd %xmm14, 16(%rax)
    movsd %xmm14, 24(%rax)
    movsd %xmm14, 32(%rax)
    
.L_riemann_next:
    incq %r10
    jmp .L_riemann_loop
    
.L_riemann_done:
    
    # ===== STEP 4: Artificial Viscosity =====
    movsd -64(%rbp), %xmm0
    comisd .L_zero(%rip), %xmm0
    je .L_exit
    
    xorq %r10, %r10
    
.L_visc_loop:
    cmpq -8(%rbp), %r10
    jge .L_exit
    
    # nu = cvisc * max(u_A - u_B, 0)
    movq %r10, %rax
    addq $3, %rax
    imulq $56, %rax
    movsd 8(%rsi,%rax), %xmm1   # u_A
    
    movq %r10, %rax
    addq $4, %rax
    imulq $56, %rax
    movsd 8(%rsi,%rax), %xmm2   # u_B
    
    subsd %xmm2, %xmm1
    maxsd .L_zero(%rip), %xmm1
    mulsd %xmm0, %xmm1         # nu
    
    # Add to flux
    movq %r10, %rax
    imulq $40, %rax
    addq -72(%rbp), %rax
    
    movsd (%rax), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rax)
    
    incq %r10
    jmp .L_visc_loop
    
.L_exit:
    movq %rbp, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq

.section .rodata
.align 8
.L_zero:      .double 0.0
.L_one:       .double 1.0
.L_p5:        .double 0.5
.L_01:        .double 0.1
.L_03:        .double 0.3
.L_06:        .double 0.6
.L_025:       .double 0.25
.L_2:         .double 2.0
.L_3:         .double 3.0
.L_4:         .double 4.0
.L_5:         .double 5.0
.L_6:         .double 6.0
.L_7:         .double 7.0
.L_11:        .double 11.0
.L_010:       .double 0.10
.L_050:       .double 0.50
.L_075:       .double 0.75
.L_085:       .double 0.85
.L_1312:      .double 1.08333333333
.L_1e36:      .double 1.0e-36
.L_1e99:      .double 1.0e-99
.L_absmask:   .quad 0x7FFFFFFFFFFFFFFF
              .quad 0x7FFFFFFFFFFFFFFF
