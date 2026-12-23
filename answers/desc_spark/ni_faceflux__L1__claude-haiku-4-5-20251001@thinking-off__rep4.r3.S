.globl ni_faceflux
.type ni_faceflux, @function

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $0x4000, %rsp
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Arguments:
    # rdi: n
    # rsi: q
    # rdx: shock
    # rcx: hybrid
    # xmm0: tiny
    # xmm1: smalldens
    # xmm2: smallpres
    # xmm3: cvisc
    # r8: flux
    
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = q
    mov %rdx, %r14           # r14 = shock
    mov %rcx, %r15           # r15 = hybrid
    mov %r8, %rbx            # rbx = flux
    
    movsd %xmm0, -8(%rbp)    # tiny
    movsd %xmm1, -16(%rbp)   # smalldens
    movsd %xmm2, -24(%rbp)   # smallpres
    movsd %xmm3, -32(%rbp)   # cvisc
    
    # Local arrays on stack:
    # flat[-1..n] at -200(%rbp)
    # left[-1..n] at -1000(%rbp), 56 bytes per cell (7 doubles)
    # right[-1..n] at -2000(%rbp), 56 bytes per cell
    
    lea -200(%rbp), %rax
    mov %rax, -40(%rbp)      # flat base
    lea -1000(%rbp), %rax
    mov %rax, -48(%rbp)      # left base
    lea -2000(%rbp), %rax
    mov %rax, -56(%rbp)      # right base
    
    # ===== STEP 1: Flattening =====
    mov $-1, %r8             # c = -1
    
.L_flatten_loop:
    cmp %r12, %r8
    jg .L_flatten_done
    
    # Compute pressures: p[c-2], p[c-1], p[c], p[c+1], p[c+2]
    mov %r8, %rax
    add $3, %rax             # base index for cell c in q
    
    # Load pressures (index 4 in 7-double struct)
    mov %rax, %rcx
    sub $2, %rcx
    movsd 32(%r13,%rcx,8), %xmm4  # p[c-2]
    
    mov %rax, %rcx
    sub $1, %rcx
    movsd 32(%r13,%rcx,8), %xmm5  # p[c-1]
    
    movsd 32(%r13,%rax,8), %xmm6  # p[c]
    
    mov %rax, %rcx
    add $1, %rcx
    movsd 32(%r13,%rcx,8), %xmm7  # p[c+1]
    
    mov %rax, %rcx
    add $2, %rcx
    movsd 32(%r13,%rcx,8), %xmm8  # p[c+2]
    
    # d1 = |p[c+1] - p[c-1]|
    movsd %xmm7, %xmm0
    subsd %xmm5, %xmm0
    movsd .LC_abs_mask(%rip), %xmm1
    andpd %xmm1, %xmm0
    
    # d2 = |p[c+2] - p[c-2]|
    movsd %xmm8, %xmm2
    subsd %xmm4, %xmm2
    andpd %xmm1, %xmm2
    
    # b = d1 / max(d2, 1e-99)
    movsd .LC_1e99(%rip), %xmm3
    maxsd %xmm3, %xmm2
    movsd %xmm0, %xmm1
    divsd %xmm2, %xmm1
    
    # Get gamma[c] (index 5)
    movsd 40(%r13,%rax,8), %xmm2
    
    # z = d1 / (gamma[c] * p[c])
    movsd %xmm2, %xmm3
    mulsd %xmm6, %xmm3
    movsd %xmm0, %xmm4
    divsd %xmm3, %xmm4
    
    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd .LC_0p85(%rip), %xmm3
    subsd %xmm1, %xmm3
    movsd .LC_0p10(%rip), %xmm1
    divsd %xmm1, %xmm3
    movsd .LC_1(%rip), %xmm1
    minsd %xmm1, %xmm3
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm3
    
    # g = 1.0
    movsd .LC_1(%rip), %xmm1
    
    # Load u[c-1], u[c], u[c+1] (index 1)
    mov %rax, %rcx
    sub $1, %rcx
    movsd 8(%r13,%rcx,8), %xmm9   # u[c-1]
    
    movsd 8(%r13,%rax,8), %xmm10  # u[c]
    
    mov %rax, %rcx
    add $1, %rcx
    movsd 8(%r13,%rcx,8), %xmm11  # u[c+1]
    
    # if u[c+1] < u[c]
    comisd %xmm10, %xmm11
    jae .L_flatten_no_shock
    
    # g = max(a, min(1, (0.75 - z) / 0.50))
    movsd .LC_0p75(%rip), %xmm2
    subsd %xmm4, %xmm2
    movsd .LC_0p50(%rip), %xmm5
    divsd %xmm5, %xmm2
    minsd .LC_1(%rip), %xmm2
    maxsd %xmm3, %xmm2
    movsd %xmm2, %xmm1
    
.L_flatten_no_shock:
    # flat[c] = min(1, g)
    minsd .LC_1(%rip), %xmm1
    
    mov -40(%rbp), %rcx
    mov %r8, %rdx
    add $1, %rdx
    movsd %xmm1, (%rcx,%rdx,8)
    
    inc %r8
    jmp .L_flatten_loop
    
.L_flatten_done:
    
    # ===== STEP 2: WENO face states =====
    mov $-1, %r8             # c
    
.L_weno_c_loop:
    cmp %r12, %r8
    jg .L_weno_done
    
    mov $0, %r9              # k
    
.L_weno_k_loop:
    cmp $7, %r9
    jge .L_weno_c_next
    
    # Compute indices for s0..s4
    mov %r8, %rax
    sub $2, %rax
    add $3, %rax             # c-2+3
    imul $7, %rax
    add %r9, %rax
    movsd (%r13,%rax,8), %xmm0   # s0
    
    mov %r8, %rax
    sub $1, %rax
    add $3, %rax
    imul $7, %rax
    add %r9, %rax
    movsd (%r13,%rax,8), %xmm1   # s1
    
    mov %r8, %rax
    add $3, %rax
    imul $7, %rax
    add %r9, %rax
    movsd (%r13,%rax,8), %xmm2   # s2
    
    mov %r8, %rax
    add $1, %rax
    add $3, %rax
    imul $7, %rax
    add %r9, %rax
    movsd (%r13,%rax,8), %xmm3   # s3
    
    mov %r8, %rax
    add $2, %rax
    add $3, %rax
    imul $7, %rax
    add %r9, %rax
    movsd (%r13,%rax,8), %xmm4   # s4
    
    # Compute WENO stencils
    # R1 = (2*s0 - 7*s1 + 11*s2)/6
    movsd %xmm0, %xmm5
    mulsd .LC_2(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd .LC_7(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd .LC_11(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd .LC_6(%rip), %xmm5
    
    # R2 = (-s1 + 5*s2 + 2*s3)/6
    movsd %xmm1, %xmm6
    mulsd .LC_m1(%rip), %xmm6
    movsd %xmm2, %xmm7
    mulsd .LC_5(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    mulsd .LC_2(%rip), %xmm7
    addsd %xmm7, %xmm6
    divsd .LC_6(%rip), %xmm6
    
    # R3 = (2*s2 + 5*s3 - s4)/6
    movsd %xmm2, %xmm7
    mulsd .LC_2(%rip), %xmm7
    movsd %xmm3, %xmm10
    mulsd .LC_5(%rip), %xmm10
    addsd %xmm10, %xmm7
    movsd %xmm4, %xmm10
    mulsd .LC_m1(%rip), %xmm10
    addsd %xmm10, %xmm7
    divsd .LC_6(%rip), %xmm7
    
    # L1 = (-s0 + 5*s1 + 2*s2)/6
    movsd %xmm0, %xmm10
    mulsd .LC_m1(%rip), %xmm10
    movsd %xmm1, %xmm11
    mulsd .LC_5(%rip), %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm2, %xmm11
    mulsd .LC_2(%rip), %xmm11
    addsd %xmm11, %xmm10
    divsd .LC_6(%rip), %xmm10
    
    # L2 = (2*s1 + 5*s2 - s3)/6
    movsd %xmm1, %xmm11
    mulsd .LC_2(%rip), %xmm11
    movsd %xmm2, %xmm12
    mulsd .LC_5(%rip), %xmm12
    addsd %xmm12, %xmm11
    movsd %xmm3, %xmm12
    mulsd .LC_m1(%rip), %xmm12
    addsd %xmm12, %xmm11
    divsd .LC_6(%rip), %xmm11
    
    # L3 = (11*s2 - 7*s3 + 2*s4)/6
    movsd %xmm2, %xmm12
    mulsd .LC_11(%rip), %xmm12
    movsd %xmm3, %xmm13
    mulsd .LC_7(%rip), %xmm13
    subsd %xmm13, %xmm12
    movsd %xmm4, %xmm13
    mulsd .LC_2(%rip), %xmm13
    addsd %xmm13, %xmm12
    divsd .LC_6(%rip), %xmm12
    
    # Save stencils on stack
    movsd %xmm5, -64(%rbp)   # R1
    movsd %xmm6, -72(%rbp)   # R2
    movsd %xmm7, -80(%rbp)   # R3
    movsd %xmm10, -88(%rbp)  # L1
    movsd %xmm11, -96(%rbp)  # L2
    movsd %xmm12, -104(%rbp) # L3
    
    # Compute smoothness indicators
    # b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
    movsd %xmm0, %xmm13
    movsd %xmm1, %xmm14
    mulsd .LC_2(%rip), %xmm14
    subsd %xmm14, %xmm13
    addsd %xmm2, %xmm13
    movsd %xmm13, %xmm14
    mulsd %xmm14, %xmm14
    mulsd .LC_13o12(%rip), %xmm14
    
    movsd %xmm0, %xmm13
    movsd %xmm1, %xmm15
    mulsd .LC_4(%rip), %xmm15
    subsd %xmm15, %xmm13
    movsd %xmm2, %xmm15
    mulsd .LC_3(%rip), %xmm15
    addsd %xmm15, %xmm13
    movsd %xmm13, %xmm15
    mulsd %xmm15, %xmm15
    mulsd .LC_0p25(%rip), %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm14, -112(%rbp) # b1
    
    # b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
    movsd %xmm1, %xmm13
    movsd %xmm2, %xmm14
    mulsd .LC_2(%rip), %xmm14
    subsd %xmm14, %xmm13
    addsd %xmm3, %xmm13
    movsd %xmm13, %xmm14
    mulsd %xmm14, %xmm14
    mulsd .LC_13o12(%rip), %xmm14
    
    movsd %xmm1, %xmm13
    subsd %xmm3, %xmm13
    movsd %xmm13, %xmm15
    mulsd %xmm15, %xmm15
    mulsd .LC_0p25(%rip), %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm14, -120(%rbp) # b2
    
    # b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
    movsd %xmm2, %xmm13
    movsd %xmm3, %xmm14
    mulsd .LC_2(%rip), %xmm14
    subsd %xmm14, %xmm13
    addsd %xmm4, %xmm13
    movsd %xmm13, %xmm14
    mulsd %xmm14, %xmm14
    mulsd .LC_13o12(%rip), %xmm14
    
    movsd %xmm2, %xmm13
    mulsd .LC_3(%rip), %xmm13
    movsd %xmm3, %xmm15
    mulsd .LC_4(%rip), %xmm15
    subsd %xmm15, %xmm13
    addsd %xmm4, %xmm13
    movsd %xmm13, %xmm15
    mulsd %xmm15, %xmm15
    mulsd .LC_0p25(%rip), %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm14, -128(%rbp) # b3
    
    # tau = |b1 - b3|
    movsd -112(%rbp), %xmm13
    movsd -128(%rbp), %xmm14
    subsd %xmm14, %xmm13
    movsd .LC_abs_mask(%rip), %xmm15
    andpd %xmm15, %xmm13
    movsd %xmm13, -136(%rbp) # tau
    
    # Compute weights: ck = 1 + tau/(bk + 1e-36)
    movsd .LC_1e36(%rip), %xmm15
    
    movsd -112(%rbp), %xmm13
    addsd %xmm15, %xmm13
    movsd -136(%rbp), %xmm14
    divsd %xmm13, %xmm14
    addsd .LC_1(%rip), %xmm14
    movsd %xmm14, -144(%rbp) # c1
    
    movsd -120(%rbp), %xmm13
    addsd %xmm15, %xmm13
    movsd -136(%rbp), %xmm14
    divsd %xmm13, %xmm14
    addsd .LC_1(%rip), %xmm14
    movsd %xmm14, -152(%rbp) # c2
    
    movsd -128(%rbp), %xmm13
    addsd %xmm15, %xmm13
    movsd -136(%rbp), %xmm14
    divsd %xmm13, %xmm14
    addsd .LC_1(%rip), %xmm14
    movsd %xmm14, -160(%rbp) # c3
    
    # Right weights normalized
    movsd -144(%rbp), %xmm13
    mulsd .LC_0p1(%rip), %xmm13
    movsd %xmm13, %xmm14
    
    movsd -152(%rbp), %xmm13
    mulsd .LC_0p6(%rip), %xmm13
    addsd %xmm13, %xmm14
    
    movsd -160(%rbp), %xmm13
    mulsd .LC_0p3(%rip), %xmm13
    addsd %xmm13, %xmm14 # sum of unnormalized weights
    
    movsd -144(%rbp), %xmm0
    mulsd .LC_0p1(%rip), %xmm0
    divsd %xmm14, %xmm0
    
    movsd -152(%rbp), %xmm1
    mulsd .LC_0p6(%rip), %xmm1
    divsd %xmm14, %xmm1
    
    movsd -160(%rbp), %xmm2
    mulsd .LC_0p3(%rip), %xmm2
    divsd %xmm14, %xmm2
    
    # r = w1*R1 + w2*R2 + w3*R3
    movsd -64(%rbp), %xmm3
    mulsd %xmm0, %xmm3
    movsd -72(%rbp), %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm3
    movsd -80(%rbp), %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, -168(%rbp) # r
    
    # Left weights normalized
    movsd -144(%rbp), %xmm13
    mulsd .LC_0p3(%rip), %xmm13
    movsd %xmm13, %xmm14
    
    movsd -152(%rbp), %xmm13
    mulsd .LC_0p6(%rip), %xmm13
    addsd %xmm13, %xmm14
    
    movsd -160(%rbp), %xmm13
    mulsd .LC_0p1(%rip), %xmm13
    addsd %xmm13, %xmm14 # sum
    
    movsd -144(%rbp), %xmm0
    mulsd .LC_0p3(%rip), %xmm0
    divsd %xmm14, %xmm0
    
    movsd -152(%rbp), %xmm1
    mulsd .LC_0p6(%rip), %xmm1
    divsd %xmm14, %xmm1
    
    movsd -160(%rbp), %xmm2
    mulsd .LC_0p1(%rip), %xmm2
    divsd %xmm14, %xmm2
    
    # l = w1*L1 + w2*L2 + w3*L3
    movsd -88(%rbp), %xmm3
    mulsd %xmm0, %xmm3
    movsd -96(%rbp), %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm3
    movsd -104(%rbp), %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, -176(%rbp) # l
    
    # Apply flattening: l = flat[c]*l + (1-flat[c])*s2, r = flat[c]*r + (1-flat[c])*s2
    mov -40(%rbp), %rcx
    mov %r8, %rdx
    add $1, %rdx
    movsd (%rcx,%rdx,8), %xmm13  # flat[c]
    
    movsd -176(%rbp), %xmm14
    movsd %xmm14, %xmm15
    mulsd %xmm13, %xmm15
    movsd .LC_1(%rip), %xmm0
    subsd %xmm13, %xmm0
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm15
    movsd %xmm15, -176(%rbp)
    
    movsd -168(%rbp), %xmm14
    movsd %xmm14, %xmm15
    mulsd %xmm13, %xmm15
    movsd .LC_1(%rip), %xmm0
    subsd %xmm13, %xmm0
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm15
    movsd %xmm15, -168(%rbp)
    
    # Monotonicity: if (r-s2)*(s2-l) <= 0 then l=s2, r=s2
    movsd -168(%rbp), %xmm14
    subsd %xmm2, %xmm14
    movsd %xmm2, %xmm0
    movsd -176(%rbp), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm0, %xmm14
    
    comisd .LC_0(%rip), %xmm14
    ja .L_weno_no_mono
    
    movsd %xmm2, -176(%rbp)
    movsd %xmm2, -168(%rbp)
    
.L_weno_no_mono:
    # Apply limiter to density and pressure
    cmp $0, %r9
    jne .L_weno_not_rho
    movsd -16(%rbp), %xmm0
    movsd -176(%rbp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, -176(%rbp)
    movsd -168(%rbp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, -168(%rbp)
    
.L_weno_not_rho:
    cmp $4, %r9
    jne .L_weno_not_pres
    movsd -24(%rbp), %xmm0
    movsd -176(%rbp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, -176(%rbp)
    movsd -168(%rbp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, -168(%rbp)
    
.L_weno_not_pres:
    # Store left[c][k] and right[c][k]
    mov -48(%rbp), %rcx
    mov -56(%rbp), %rdx
    mov %r8, %rax
    add $1, %rax
    imul $56, %rax
    add %r9, %rax
    shl $3, %rax
    
    movsd -176(%rbp), %xmm0
    movsd %xmm0, (%rcx,%rax,1)
    
    movsd -168(%rbp), %xmm1
    movsd %xmm1, (%rdx,%rax,1)
    
    inc %r9
    jmp .L_weno_k_loop
    
.L_weno_c_next:
    inc %r8
    jmp .L_weno_c_loop
    
.L_weno_done:
    
    # ===== STEP 3 & 4: Riemann solver and flux =====
    xor %r8, %r8             # f = 0
    
.L_flux_loop:
    cmp %r12, %r8
    jg .L_flux_end
    
    # Load L state from right[f-1] and R state from left[f]
    mov -56(%rbp), %rcx      # right base
    mov -48(%rbp), %rdx      # left base
    
    mov %r8, %rax
    sub $1, %rax
    imul $56, %rax
    
    # L state from right[f-1]
    movsd (%rcx,%rax,1), %xmm0   # rho_L
    movsd 8(%rcx,%rax,1), %xmm1  # u_L
    movsd 16(%rcx,%rax,1), %xmm2 # v_L
    movsd 24(%rcx,%rax,1), %xmm3 # w_L
    movsd 32(%rcx,%rax,1), %xmm4 # p_L
    movsd 40(%rcx,%rax,1), %xmm5 # gamma_L
    movsd 48(%rcx,%rax,1), %xmm6 # re_L
    
    mov %r8, %rax
    imul $56, %rax
    
    # R state from left[f]
    movsd (%rdx,%rax,1), %xmm7   # rho_R
    movsd 8(%rdx,%rax,1), %xmm8  # u_R
    movsd 16(%rdx,%rax,1), %xmm9 # v_R
    movsd 24(%rdx,%rax,1), %xmm10 # w_R
    movsd 32(%rdx,%rax,1), %xmm11 # p_R
    movsd 40(%rdx,%rax,1), %xmm12 # gamma_R
    movsd 48(%rdx,%rax,1), %xmm13 # re_R
    
    # Check tiny condition
    movsd -8(%rbp), %xmm14
    minsd %xmm0, %xmm14
    minsd %xmm7, %xmm14
    minsd %xmm4, %xmm14
    minsd %xmm11, %xmm14
    
    comisd -8(%rbp), %xmm14
    jb .L_flux_tiny
    
    # Compute sound speeds
    movsd %xmm5, %xmm14
    mulsd %xmm4, %xmm14
    divsd %xmm0, %xmm14
    sqrtsd %xmm14, %xmm14        # c_L
    
    movsd %xmm12, %xmm15
    mulsd %xmm11, %xmm15
    divsd %xmm7, %xmm15
    sqrtsd %xmm15, %xmm15        # c_R
    
    # SL, SR
    movsd %xmm1, %xmm0_cpy
    subsd %xmm14, %xmm0_cpy      # u_L - c_L
    movsd %xmm8, %xmm1_cpy
    subsd %xmm15, %xmm1_cpy      # u_R - c_R
    minsd %xmm1_cpy, %xmm0_cpy   # SL
    
    movsd %xmm1, %xmm1_vel
    addsd %xmm14, %xmm1_vel      # u_L + c_L
    movsd %xmm8, %xmm8_sr
    addsd %xmm15, %xmm8_sr       # u_R + c_R
    maxsd %xmm8_sr, %xmm1_vel    # SR
    
    # Save states
    movsd %xmm0, -184(%rbp)
    movsd %xmm1, -192(%rbp)
    movsd %xmm2, -200(%rbp)
    movsd %xmm3, -208(%rbp)
    movsd %xmm4, -216(%rbp)
    movsd %xmm6, -224(%rbp)
    movsd %xmm7, -232(%rbp)
    movsd %xmm8, -240(%rbp)
    movsd %xmm9, -248(%rbp)
    movsd %xmm10, -256(%rbp)
    movsd %xmm11, -264(%rbp)
    movsd %xmm13, -272(%rbp)
    movsd %xmm0_cpy, -280(%rbp)  # SL
    movsd %xmm1_vel, -288(%rbp)  # SR
    
    # Riemann solver logic
    cmp $0, %r15
    je .L_flux_std_riemann
    
    # Check for shock
    mov %r8, %rax
    sub $1, %rax
    mov (%r14,%rax,8), %rcx
    mov %r8, %rax
    mov (%r14,%rax,8), %rdx
    or %rdx, %rcx
    cmp $0, %rcx
    je .L_flux_std_riemann
    
    # Hybrid HLL
    movsd -280(%rbp), %xmm0      # SL
    movsd -288(%rbp), %xmm1      # SR
    
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm0
    ja .L_flux_hll_fl
    comisd %xmm2, %xmm1
    jb .L_flux_hll_fr
    
    # HLL interior: needs complex computation, skip for now
    jmp .L_flux_std_riemann
    
.L_flux_hll_fl:
    jmp .L_flux_fl
.L_flux_hll_fr:
    jmp .L_flux_fr
    
.L_flux_std_riemann:
    movsd -280(%rbp), %xmm0      # SL
    movsd -288(%rbp), %xmm1      # SR
    
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm0
    jge .L_flux_fl
    comisd %xmm2, %xmm1
    jl .L_flux_fr
    
    # HLLC - simplified here
    jmp .L_flux_fl
    
.L_flux_fl:
    # Compute F_L
    movsd -184(%rbp), %xmm0      # rho_L
    movsd -192(%rbp), %xmm1      # u_L
    movsd -200(%rbp), %xmm2      # v_L
    movsd -208(%rbp), %xmm3      # w_L
    movsd -216(%rbp), %xmm4      # p_L
    movsd -224(%rbp), %xmm5      # re_L
    
    # F[0] = rho*u
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    
    # F[1] = rho*u*u + p
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm4, %xmm7
    
    # F[2] = rho*u*v
    movsd %xmm0, %xmm8
    mulsd %xmm1, %xmm8
    mulsd %xmm2, %xmm8
    
    # F[3] = rho*u*w
    movsd %xmm0, %xmm9
    mulsd %xmm1, %xmm9
    mulsd %xmm3, %xmm9
    
    # F[4] = (E + p)*u
    movsd %xmm1, %xmm10
    mulsd %xmm1, %xmm10
    movsd %xmm2, %xmm11
    mulsd %xmm2, %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm3, %xmm11
    mulsd %xmm3, %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm0, %xmm11
    mulsd .LC_0p5(%rip), %xmm11
    mulsd %xmm10, %xmm11
    addsd %xmm5, %xmm11
    addsd %xmm4, %xmm11
    mulsd %xmm1, %xmm11
    
    jmp .L_flux_store
    
.L_flux_fr:
    # Compute F_R
    movsd -232(%rbp), %xmm0      # rho_R
    movsd -240(%rbp), %xmm1      # u_R
    movsd -248(%rbp), %xmm2      # v_R
    movsd -256(%rbp), %xmm3      # w_R
    movsd -264(%rbp), %xmm4      # p_R
    movsd -272(%rbp), %xmm5      # re_R
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm4, %xmm7
    
    movsd %xmm0, %xmm8
    mulsd %xmm1, %xmm8
    mulsd %xmm2, %xmm8
    
    movsd %xmm0, %xmm9
    mulsd %xmm1, %xmm9
    mulsd %xmm3, %xmm9
    
    movsd %xmm1, %xmm10
    mulsd %xmm1, %xmm10
    movsd %xmm2, %xmm11
    mulsd %xmm2, %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm3, %xmm11
    mulsd %xmm3, %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm0, %xmm11
    mulsd .LC_0p5(%rip), %xmm11
    mulsd %xmm10, %xmm11
    addsd %xmm5, %xmm11
    addsd %xmm4, %xmm11
    mulsd %xmm1, %xmm11
    
.L_flux_store:
    mov %r8, %rax
    imul $5, %rax
    shl $3, %rax
    
    movsd %xmm6, (%rbx,%rax,1)
    movsd %xmm7, 8(%rbx,%rax,1)
    movsd %xmm8, 16(%rbx,%rax,1)
    movsd %xmm9, 24(%rbx,%rax,1)
    movsd %xmm11, 32(%rbx,%rax,1)
    
    jmp .L_flux_visc
    
.L_flux_tiny:
    # Zero flux
    mov %r8, %rax
    imul $5, %rax
    shl $3, %rax
    
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rbx,%rax,1)
    movsd %xmm0, 8(%rbx,%rax,1)
    movsd %xmm0, 16(%rbx,%rax,1)
    movsd %xmm0, 24(%rbx,%rax,1)
    movsd %xmm0, 32(%rbx,%rax,1)
    
.L_flux_visc:
    # Artificial viscosity
    movsd -32(%rbp), %xmm0       # cvisc
    comisd .LC_0(%rip), %xmm0
    je .L_flux_next
    
    # nu = cvisc * max(u_A - u_B, 0)
    mov %r8, %rax
    sub $1, %rax
    add $3, %rax
    imul $7, %rax
    movsd 8(%r13,%rax,8), %xmm1   # u_A
    
    mov %r8, %rax
    add $3, %rax
    imul $7, %rax
    movsd 8(%r13,%rax,8), %xmm2   # u_B
    
    movsd %xmm1, %xmm3
    subsd %xmm2, %xmm3
    xorpd %xmm4, %xmm4
    maxsd %xmm4, %xmm3
    mulsd %xmm0, %xmm3            # nu
    
    # Load cell states from q
    mov %r8, %rax
    sub $1, %rax
    add $3, %rax
    imul $7, %rax
    
    movsd (%r13,%rax,8), %xmm4    # rho_A
    movsd 8(%r13,%rax,8), %xmm5   # u_A
    movsd 16(%r13,%rax,8), %xmm6  # v_A
    movsd 24(%r13,%rax,8), %xmm7  # w_A
    movsd 48(%r13,%rax,8), %xmm8  # re_A
    
    mov %r8, %rax
    add $3, %rax
    imul $7, %rax
    
    movsd (%r13,%rax,8), %xmm9    # rho_B
    movsd 8(%r13,%rax,8), %xmm10  # u_B
    movsd 16(%r13,%rax,8), %xmm11 # v_B
    movsd 24(%r13,%rax,8), %xmm12 # w_B
    movsd 48(%r13,%rax,8), %xmm13 # re_B
    
    # C_A components
    movsd %xmm4, %xmm14          # rho_A
    movsd %xmm4, %xmm15
    mulsd %xmm5, %xmm15          # rho_A*u_A
    movsd %xmm4, %xmm0
    mulsd %xmm6, %xmm0           # rho_A*v_A
    movsd %xmm4, %xmm1
    mulsd %xmm7, %xmm1           # rho_A*w_A
    movsd %xmm5, %xmm2
    mulsd %xmm5, %xmm2
    movsd %xmm6, %xmm_v2
    mulsd %xmm6, %xmm_v2
    addsd %xmm_v2, %xmm2
    movsd %xmm7, %xmm_w2
    mulsd %xmm7, %xmm_w2
    addsd %xmm_w2, %xmm2
    movsd %xmm4, %xmm_cva4
    mulsd .LC_0p5(%rip), %xmm_cva4
    mulsd %xmm2, %xmm_cva4
    addsd %xmm8, %xmm_cva4
    
    # C_B components
    movsd %xmm9, %xmm2           # rho_B
    movsd %xmm9, %xmm_cb1
    mulsd %xmm10, %xmm_cb1       # rho_B*u_B
    movsd %xmm9, %xmm_cb2
    mulsd %xmm11, %xmm_cb2       # rho_B*v_B
    movsd %xmm9, %xmm_cb3
    mulsd %xmm12, %xmm_cb3       # rho_B*w_B
    movsd %xmm10, %xmm_kb2
    mulsd %xmm10, %xmm_kb2
    movsd %xmm11, %xmm_kb3
    mulsd %xmm11, %xmm_kb3
    addsd %xmm_kb3, %xmm_kb2
    movsd %xmm12, %xmm_kb4
    mulsd %xmm12, %xmm_kb4
    addsd %xmm_kb4, %xmm_kb2
    movsd %xmm9, %xmm_cb4
    mulsd .LC_0p5(%rip), %xmm_cb4
    mulsd %xmm_kb2, %xmm_cb4
    addsd %xmm13, %xmm_cb4
    
    # Add viscous flux components
    mov %r8, %rax
    imul $5, %rax
    shl $3, %rax
    
    movsd (%rbx,%rax,1), %xmm2
    movsd %xmm3, %xmm_temp
    mulsd %xmm14, %xmm_temp
    subsd %xmm2, %xmm_temp
    mulsd %xmm3, %xmm_temp
    addsd (%rbx,%rax,1), %xmm_temp
    movsd %xmm_temp, (%rbx,%rax,1)
    
.L_flux_next:
    inc %r8
    jmp .L_flux_loop
    
.L_flux_end:
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret

.section .rodata
.align 8
.LC_0: .double 0.0
.LC_1: .double 1.0
.LC_2: .double 2.0
.LC_3: .double 3.0
.LC_4: .double 4.0
.LC_5: .double 5.0
.LC_6: .double 6.0
.LC_7: .double 7.0
.LC_11: .double 11.0
.LC_m1: .double -1.0
.LC_0p1: .double 0.1
.LC_0p25: .double 0.25
.LC_0p3: .double 0.3
.LC_0p5: .double 0.5
.LC_0p6: .double 0.6
.LC_0p10: .double 0.10
.LC_0p50: .double 0.50
.LC_0p75: .double 0.75
.LC_0p85: .double 0.85
.LC_13o12: .double 1.083333333333333
.LC_1e36: .double 1e-36
.LC_1e99: .double 1e-99
.LC_abs_mask: .quad 0x7fffffffffffffff
