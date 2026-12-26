.globl ni_faceflux
.text
.align 16

ni_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    subq $256, %rsp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Arguments:
    # rdi = n, rsi = q, rdx = shock, rcx = hybrid
    # xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
    # r8 = flux
    
    movq %rdi, -8(%rbp)
    movq %rsi, -16(%rbp)
    movq %rdx, -24(%rbp)
    movq %rcx, -32(%rbp)
    movsd %xmm0, -40(%rbp)
    movsd %xmm1, -48(%rbp)
    movsd %xmm2, -56(%rbp)
    movsd %xmm3, -64(%rbp)
    movq %r8, -72(%rbp)
    
    # Allocate workspace for flat, left, right
    movq %rdi, %rax
    addq $2, %rax
    imulq $56, %rax
    movq %rax, %r13
    addq %rax, %rax
    movq %rax, %r14
    addq %rax, %rax
    subq %rax, %rsp
    andq $-32, %rsp
    
    movq %rsp, %rbx
    leaq (%rbx,%r13), %r14
    leaq (%rbx,%r13,2), %r15
    
    # ===== STEP 1: Flattening coefficients =====
    movq $-1, %r10
    
.L_flatten_loop:
    cmpq -8(%rbp), %r10
    jg .L_flatten_done
    
    movq %r10, %rax
    addq $3, %rax
    imulq $56, %rax
    movq -16(%rbp), %r11
    
    movsd -112(%r11,%rax), %xmm4
    movsd -56(%r11,%rax), %xmm5
    movsd 32(%r11,%rax), %xmm6
    movsd 88(%r11,%rax), %xmm7
    movsd 144(%r11,%rax), %xmm8
    movsd 8(%r11,%rax), %xmm9
    movsd 40(%r11,%rax), %xmm10
    movsd 64(%r11,%rax), %xmm11
    
    movsd %xmm7, %xmm0
    subsd %xmm5, %xmm0
    andpd .L_absmask(%rip), %xmm0
    
    movsd %xmm8, %xmm2
    subsd %xmm4, %xmm2
    andpd .L_absmask(%rip), %xmm2
    
    movsd .L_1e99(%rip), %xmm3
    maxsd %xmm3, %xmm2
    movsd %xmm0, %xmm1
    divsd %xmm2, %xmm1
    
    movsd %xmm10, %xmm2
    mulsd %xmm6, %xmm2
    movsd %xmm0, %xmm3
    divsd %xmm2, %xmm3
    
    movsd .L_p85(%rip), %xmm2
    subsd %xmm1, %xmm2
    divsd .L_p10(%rip), %xmm2
    maxsd .L_zero(%rip), %xmm2
    minsd .L_one(%rip), %xmm2
    
    movsd .L_one(%rip), %xmm4
    
    movsd %xmm11, %xmm5
    subsd %xmm9, %xmm5
    comisd .L_zero(%rip), %xmm5
    jge .L_skip_shock
    
    movsd .L_p75(%rip), %xmm4
    subsd %xmm3, %xmm4
    divsd .L_p50(%rip), %xmm4
    minsd .L_one(%rip), %xmm4
    maxsd %xmm2, %xmm4
    
.L_skip_shock:
    minsd .L_one(%rip), %xmm4
    movq %r10, %rax
    addq $1, %rax
    movsd %xmm4, (%rbx,%rax,8)
    
    incq %r10
    jmp .L_flatten_loop
    
.L_flatten_done:
    
    # ===== STEP 2: Face states (WENO reconstruction) =====
    movq $-1, %r10
    
.L_facestate_loop:
    cmpq -8(%rbp), %r10
    jg .L_facestate_done
    
    xorq %rcx, %rcx
    
.L_var_loop:
    cmpq $7, %rcx
    jge .L_next_cell
    
    movq %r10, %rax
    addq $1, %rax
    imulq $56, %rax
    addq %rcx, %rax
    imulq $8, %rax
    movq -16(%rbp), %r11
    
    movsd -112(%r11,%rax), %xmm0
    movsd -56(%r11,%rax), %xmm1
    movsd (%r11,%rax), %xmm2
    movsd 56(%r11,%rax), %xmm3
    movsd 112(%r11,%rax), %xmm4
    
    # R1 = (2*s0 - 7*s1 + 11*s2)/6
    movsd %xmm0, %xmm5
    mulsd .L_2(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd .L_7(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd .L_11(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd .L_6(%rip), %xmm5
    
    # R2 = (-s1 + 5*s2 + 2*s3)/6 = (5*s2 + 2*s3 - s1)/6
    movsd %xmm2, %xmm6
    mulsd .L_5(%rip), %xmm6
    movsd %xmm3, %xmm7
    mulsd .L_2(%rip), %xmm7
    addsd %xmm7, %xmm6
    subsd %xmm1, %xmm6
    divsd .L_6(%rip), %xmm6
    
    # R3 = (2*s2 + 5*s3 - s4)/6
    movsd %xmm2, %xmm7
    mulsd .L_2(%rip), %xmm7
    movsd %xmm3, %xmm8
    mulsd .L_5(%rip), %xmm8
    addsd %xmm8, %xmm7
    subsd %xmm4, %xmm7
    divsd .L_6(%rip), %xmm7
    
    # L1 = (-s0 + 5*s1 + 2*s2)/6 = (5*s1 + 2*s2 - s0)/6
    movsd %xmm1, %xmm8
    mulsd .L_5(%rip), %xmm8
    movsd %xmm2, %xmm9
    mulsd .L_2(%rip), %xmm9
    addsd %xmm9, %xmm8
    subsd %xmm0, %xmm8
    divsd .L_6(%rip), %xmm8
    
    # L2 = (2*s1 + 5*s2 - s3)/6
    movsd %xmm1, %xmm9
    mulsd .L_2(%rip), %xmm9
    movsd %xmm2, %xmm10
    mulsd .L_5(%rip), %xmm10
    addsd %xmm10, %xmm9
    subsd %xmm3, %xmm9
    divsd .L_6(%rip), %xmm9
    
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
    
    # b1 = 13/12*(s0-2*s1+s2)^2 + 0.25*(s0-4*s1+3*s2)^2
    movsd %xmm0, %xmm11
    movsd %xmm1, %xmm12
    mulsd .L_2(%rip), %xmm12
    subsd %xmm12, %xmm11
    addsd %xmm2, %xmm11
    movsd %xmm11, %xmm12
    mulsd %xmm11, %xmm12
    mulsd .L_1312(%rip), %xmm12
    
    movsd %xmm0, %xmm11
    movsd %xmm1, %xmm13
    mulsd .L_4(%rip), %xmm13
    subsd %xmm13, %xmm11
    movsd %xmm2, %xmm13
    mulsd .L_3(%rip), %xmm13
    addsd %xmm13, %xmm11
    movsd %xmm11, %xmm13
    mulsd %xmm11, %xmm13
    mulsd .L_025(%rip), %xmm13
    addsd %xmm13, %xmm12
    
    # b2 = 13/12*(s1-2*s2+s3)^2 + 0.25*(s1-s3)^2
    movsd %xmm1, %xmm13
    movsd %xmm2, %xmm11
    mulsd .L_2(%rip), %xmm11
    subsd %xmm11, %xmm13
    addsd %xmm3, %xmm13
    movsd %xmm13, %xmm14
    mulsd %xmm13, %xmm14
    mulsd .L_1312(%rip), %xmm14
    
    movsd %xmm1, %xmm11
    subsd %xmm3, %xmm11
    movsd %xmm11, %xmm13
    mulsd %xmm11, %xmm13
    mulsd .L_025(%rip), %xmm13
    addsd %xmm13, %xmm14
    
    # b3 = 13/12*(s2-2*s3+s4)^2 + 0.25*(3*s2-4*s3+s4)^2
    movsd %xmm2, %xmm11
    movsd %xmm3, %xmm13
    mulsd .L_2(%rip), %xmm13
    subsd %xmm13, %xmm11
    addsd %xmm4, %xmm11
    movsd %xmm11, %xmm13
    mulsd %xmm11, %xmm13
    mulsd .L_1312(%rip), %xmm13
    
    movsd %xmm2, %xmm11
    mulsd .L_3(%rip), %xmm11
    movsd %xmm3, %xmm15
    mulsd .L_4(%rip), %xmm15
    subsd %xmm15, %xmm11
    addsd %xmm4, %xmm11
    movsd %xmm11, %xmm15
    mulsd %xmm11, %xmm15
    mulsd .L_025(%rip), %xmm15
    addsd %xmm15, %xmm13
    
    # tau = |b1 - b3|
    movsd %xmm12, %xmm11
    subsd %xmm13, %xmm11
    andpd .L_absmask(%rip), %xmm11
    
    # c1, c2, c3
    movsd .L_1e36(%rip), %xmm15
    
    movsd %xmm12, %xmm0
    addsd %xmm15, %xmm0
    movsd %xmm11, %xmm1
    divsd %xmm0, %xmm1
    addsd .L_one(%rip), %xmm1
    
    movsd %xmm14, %xmm0
    addsd %xmm15, %xmm0
    movsd %xmm11, %xmm3
    divsd %xmm0, %xmm3
    addsd .L_one(%rip), %xmm3
    
    movsd %xmm13, %xmm0
    addsd %xmm15, %xmm0
    movsd %xmm11, %xmm4
    divsd %xmm0, %xmm4
    addsd .L_one(%rip), %xmm4
    
    # Right weights
    movsd .L_01(%rip), %xmm0
    mulsd %xmm1, %xmm0
    movsd .L_06(%rip), %xmm2
    mulsd %xmm3, %xmm2
    movsd .L_03(%rip), %xmm6
    mulsd %xmm4, %xmm6
    
    movsd %xmm0, %xmm7
    addsd %xmm2, %xmm7
    addsd %xmm6, %xmm7
    
    divsd %xmm7, %xmm0
    divsd %xmm7, %xmm2
    divsd %xmm7, %xmm6
    
    movsd %xmm5, %xmm8
    mulsd %xmm0, %xmm8
    movsd %xmm6, %xmm9
    mulsd %xmm2, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm6, %xmm9
    mulsd %xmm6, %xmm9
    addsd %xmm9, %xmm8
    
    # Left weights
    movsd .L_03(%rip), %xmm0
    mulsd %xmm1, %xmm0
    movsd .L_06(%rip), %xmm2
    mulsd %xmm3, %xmm2
    movsd .L_01(%rip), %xmm6
    mulsd %xmm4, %xmm6
    
    movsd %xmm0, %xmm7
    addsd %xmm2, %xmm7
    addsd %xmm6, %xmm7
    
    divsd %xmm7, %xmm0
    divsd %xmm7, %xmm2
    divsd %xmm7, %xmm6
    
    movsd %xmm8, %xmm9
    mulsd %xmm0, %xmm9
    movsd %xmm8, %xmm10
    mulsd %xmm2, %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm10, %xmm10
    mulsd %xmm6, %xmm10
    addsd %xmm10, %xmm9
    
    # Apply flattening
    movq %r10, %rax
    addq $1, %rax
    movsd (%rbx,%rax,8), %xmm11
    
    movsd .L_one(%rip), %xmm12
    subsd %xmm11, %xmm12
    
    movsd %xmm9, %xmm13
    mulsd %xmm11, %xmm13
    movsd %xmm2, %xmm0
    mulsd %xmm12, %xmm0
    addsd %xmm0, %xmm13
    
    movsd %xmm8, %xmm0
    mulsd %xmm11, %xmm0
    movsd %xmm2, %xmm6
    mulsd %xmm12, %xmm6
    addsd %xmm6, %xmm0
    
    # Monotonicity check
    movsd %xmm0, %xmm6
    subsd %xmm2, %xmm6
    movsd %xmm2, %xmm7
    subsd %xmm13, %xmm7
    mulsd %xmm6, %xmm7
    
    comisd .L_zero(%rip), %xmm7
    jg .L_skip_mono_fix
    movsd %xmm2, %xmm13
    movsd %xmm2, %xmm0
.L_skip_mono_fix:
    
    # Store face states
    movq %r10, %rax
    addq $1, %rax
    imulq $56, %rax
    addq %rcx, %rax
    imulq $8, %rax
    
    movsd %xmm13, (%r14,%rax)
    movsd %xmm0, (%r15,%rax)
    
    # Bounds on density
    cmpq $0, %rcx
    jne .L_skip_rho_bound
    movsd -48(%rbp), %xmm11
    movsd (%r14,%rax), %xmm13
    maxsd %xmm11, %xmm13
    movsd %xmm13, (%r14,%rax)
    movsd (%r15,%rax), %xmm0
    maxsd %xmm11, %xmm0
    movsd %xmm0, (%r15,%rax)
.L_skip_rho_bound:
    
    # Bounds on pressure
    cmpq $4, %rcx
    jne .L_skip_p_bound
    movsd -56(%rbp), %xmm11
    movsd (%r14,%rax), %xmm13
    maxsd %xmm11, %xmm13
    movsd %xmm13, (%r14,%rax)
    movsd (%r15,%rax), %xmm0
    maxsd %xmm11, %xmm0
    movsd %xmm0, (%r15,%rax)
.L_skip_p_bound:
    
    incq %rcx
    jmp .L_var_loop
    
.L_next_cell:
    incq %r10
    jmp .L_facestate_loop
    
.L_facestate_done:
    
    # ===== STEP 3: Riemann flux =====
    xorq %r10, %r10
    
.L_riemann_loop:
    cmpq -8(%rbp), %r10
    jg .L_riemann_done
    
    # Load left state (right[f-1])
    movq %r10, %rax
    subq $1, %rax
    imulq $56, %rax
    
    movsd (%r15,%rax), %xmm0
    movsd 8(%r15,%rax), %xmm1
    movsd 16(%r15,%rax), %xmm2
    movsd 24(%r15,%rax), %xmm3
    movsd 32(%r15,%rax), %xmm4
    movsd 40(%r15,%rax), %xmm5
    movsd 48(%r15,%rax), %xmm6
    
    # Load right state (left[f])
    movq %r10, %rax
    imulq $56, %rax
    
    movsd (%r14,%rax), %xmm7
    movsd 8(%r14,%rax), %xmm8
    movsd 16(%r14,%rax), %xmm9
    movsd 24(%r14,%rax), %xmm10
    movsd 32(%r14,%rax), %xmm11
    movsd 40(%r14,%rax), %xmm12
    movsd 48(%r14,%rax), %xmm13
    
    # Check tiny threshold
    movsd -40(%rbp), %xmm14
    movsd %xmm0, %xmm15
    minsd %xmm7, %xmm15
    minsd %xmm4, %xmm15
    minsd %xmm11, %xmm15
    
    comisd %xmm14, %xmm15
    jl .L_zero_flux
    
    # Compute sound speeds
    movsd %xmm5, %xmm14
    mulsd %xmm4, %xmm14
    divsd %xmm0, %xmm14
    sqrtsd %xmm14, %xmm14
    
    movsd %xmm12, %xmm15
    mulsd %xmm11, %xmm15
    divsd %xmm7, %xmm15
    sqrtsd %xmm15, %xmm15
    
    # SL = min(u_L - c_L, u_R - c_R)
    movsd %xmm1, %xmm2
    subsd %xmm14, %xmm2
    movsd %xmm8, %xmm3
    subsd %xmm15, %xmm3
    comisd %xmm3, %xmm2
    jle .L_sl_is_min
    movsd %xmm3, %xmm2
.L_sl_is_min:
    
    # SR = max(u_L + c_L, u_R + c_R)
    movsd %xmm1, %xmm3
    addsd %xmm14, %xmm3
    movsd %xmm8, %xmm8
    addsd %xmm15, %xmm8
    comisd %xmm8, %xmm3
    jge .L_sr_is_max
    movsd %xmm8, %xmm3
.L_sr_is_max:
    
    # Hybrid Riemann solver
    cmpq $0, -32(%rbp)
    je .L_no_hybrid
    movq %r10, %rax
    subq $1, %rax
    movq -24(%rbp), %r9
    cmpb $0, (%r9,%rax)
    jne .L_use_hybrid
    cmpb $0, (%r9,%r10)
    je .L_no_hybrid
    
.L_use_hybrid:
    # HLL flux
    comisd .L_zero(%rip), %xmm2
    jle .L_hll_not_all_right
    movq %r10, %rax
    subq $1, %rax
    imulq $40, %rax
    addq -72(%rbp), %rax
    jmp .L_flux_left
    
.L_hll_not_all_right:
    comisd .L_zero(%rip), %xmm3
    jge .L_hll_not_all_left
    movq %r10, %rax
    imulq $40, %rax
    addq -72(%rbp), %rax
    jmp .L_flux_right
    
.L_hll_not_all_left:
    # HLL star flux
    movq %r10, %rax
    imulq $40, %rax
    addq -72(%rbp), %rax
    movsd .L_zero(%rip), %xmm1
    movsd %xmm1, (%rax)
    movsd %xmm1, 8(%rax)
    movsd %xmm1, 16(%rax)
    movsd %xmm1, 24(%rax)
    movsd %xmm1, 32(%rax)
    jmp .L_riemann_next
    
.L_no_hybrid:
    comisd .L_zero(%rip), %xmm2
    jle .L_not_all_left
    
.L_flux_left:
    # F_L
    movq %r10, %rax
    imulq $40, %rax
    addq -72(%rbp), %rax
    
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm14, (%rax)
    
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    mulsd %xmm1, %xmm14
    addsd %xmm4, %xmm14
    movsd %xmm14, 8(%rax)
    
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    mulsd %xmm2, %xmm14
    movsd %xmm14, 16(%rax)
    
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    mulsd %xmm3, %xmm14
    movsd %xmm14, 24(%rax)
    
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm14, %xmm15
    mulsd %xmm1, %xmm15
    addsd %xmm1, %xmm15
    mulsd .L_p5(%rip), %xmm15
    addsd %xmm6, %xmm15
    addsd %xmm4, %xmm15
    mulsd %xmm1, %xmm15
    movsd %xmm15, 32(%rax)
    
    jmp .L_riemann_next
    
.L_not_all_left:
    comisd .L_zero(%rip), %xmm3
    jge .L_flux_right
    
    # HLLC simplified
    movq %r10, %rax
    imulq $40, %rax
    addq -72(%rbp), %rax
    movsd .L_zero(%rip), %xmm1
    movsd %xmm1, (%rax)
    movsd %xmm1, 8(%rax)
    movsd %xmm1, 16(%rax)
    movsd %xmm1, 24(%rax)
    movsd %xmm1, 32(%rax)
    jmp .L_riemann_next
    
.L_zero_flux:
    movq %r10, %rax
    imulq $40, %rax
    addq -72(%rbp), %rax
    movsd .L_zero(%rip), %xmm1
    movsd %xmm1, (%rax)
    movsd %xmm1, 8(%rax)
    movsd %xmm1, 16(%rax)
    movsd %xmm1, 24(%rax)
    movsd %xmm1, 32(%rax)
    jmp .L_riemann_next
    
.L_flux_right:
    # F_R
    movq %r10, %rax
    imulq $40, %rax
    addq -72(%rbp), %rax
    
    movsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm14, (%rax)
    
    movsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14
    mulsd %xmm8, %xmm14
    addsd %xmm11, %xmm14
    movsd %xmm14, 8(%rax)
    
    movsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14
    mulsd %xmm9, %xmm14
    movsd %xmm14, 16(%rax)
    
    movsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14
    mulsd %xmm10, %xmm14
    movsd %xmm14, 24(%rax)
    
    movsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm14, %xmm15
    mulsd %xmm8, %xmm15
    addsd %xmm8, %xmm15
    mulsd .L_p5(%rip), %xmm15
    addsd %xmm13, %xmm15
    addsd %xmm11, %xmm15
    mulsd %xmm8, %xmm15
    movsd %xmm15, 32(%rax)
    
.L_riemann_next:
    incq %r10
    jmp .L_riemann_loop
    
.L_riemann_done:
    
    # ===== STEP 4: Artificial viscosity =====
    movsd -64(%rbp), %xmm0
    comisd .L_zero(%rip), %xmm0
    je .L_no_viscosity
    
    xorq %r10, %r10
    
.L_visc_loop:
    cmpq -8(%rbp), %r10
    jg .L_no_viscosity
    
    # Compute nu = cvisc * max(u_A - u_B, 0)
    movq %r10, %rax
    addq $2, %rax
    imulq $56, %rax
    addq -16(%rbp), %rax
    movsd 8(%rax), %xmm1
    
    movq %r10, %rbx
    imulq $56, %rbx
    addq -16(%rbp), %rbx
    movsd 8(%rbx), %xmm2
    
    subsd %xmm2, %xmm1
    maxsd .L_zero(%rip), %xmm1
    mulsd -64(%rbp), %xmm1
    
    # Add nu * (rho_A - rho_B) to flux
    movsd (%rax), %xmm2
    movsd (%rbx), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    
    movq %r10, %rcx
    imulq $40, %rcx
    addq -72(%rbp), %rcx
    
    movsd (%rcx), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%rcx)
    
    incq %r10
    jmp .L_visc_loop
    
.L_no_viscosity:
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
.L_2:         .double 2.0
.L_3:         .double 3.0
.L_4:         .double 4.0
.L_5:         .double 5.0
.L_6:         .double 6.0
.L_7:         .double 7.0
.L_11:        .double 11.0
.L_01:        .double 0.1
.L_03:        .double 0.3
.L_06:        .double 0.6
.L_025:       .double 0.25
.L_p10:       .double 0.10
.L_p50:       .double 0.50
.L_p75:       .double 0.75
.L_p85:       .double 0.85
.L_1312:      .double 1.08333333333
.L_1e36:      .double 1.0e-36
.L_1e99:      .double 1.0e-99
.L_absmask:   .quad 0x7FFFFFFFFFFFFFFF
              .quad 0x7FFFFFFFFFFFFFFF
