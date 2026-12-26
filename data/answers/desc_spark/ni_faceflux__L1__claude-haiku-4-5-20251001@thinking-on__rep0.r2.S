.globl ni_faceflux
.text

ni_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    subq $64, %rsp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save parameters to local stack
    movq %rdi, -8(%rbp)       # n
    movq %rsi, -16(%rbp)      # q
    movq %rdx, -24(%rbp)      # shock
    movq %rcx, -32(%rbp)      # hybrid
    movsd %xmm0, -40(%rbp)    # tiny
    movsd %xmm1, -48(%rbp)    # smalldens
    movsd %xmm2, -56(%rbp)    # smallpres
    movsd %xmm3, -64(%rbp)    # cvisc
    movq 16(%rbp), %r12       # flux
    
    # Allocate workspace: 120*(n+2) for flat, left, right arrays
    movq -8(%rbp), %rax       # rax = n
    addq $2, %rax
    imulq $120, %rax
    subq %rax, %rsp
    andq $-32, %rsp
    
    movq %rsp, %r13           # r13 = flat array base
    
    # r14 = left array base = flat + 8*(n+2)
    movq -8(%rbp), %rax
    addq $2, %rax
    imulq $8, %rax
    leaq (%r13,%rax), %r14
    
    # r15 = right array base = left + 56*(n+2)
    movq -8(%rbp), %rax
    addq $2, %rax
    imulq $56, %rax
    leaq (%r14,%rax), %r15
    
    # ===== STEP 1: Compute flattening coefficients =====
    movq $-1, %rbx            # c = -1
    
.L_flatten_loop:
    cmpq -8(%rbp), %rbx
    jg .L_flatten_done
    
    # Compute offset in q for cell c: (c+3)*56
    movq %rbx, %rax
    addq $3, %rax
    imulq $56, %rax
    movq -16(%rbp), %r11      # r11 = q
    
    # Load pressures: p[c-2], p[c-1], p[c], p[c+1], p[c+2]
    movsd -112(%r11,%rax), %xmm4    # p[c-2]
    movsd -56(%r11,%rax), %xmm5     # p[c-1]
    movsd 32(%r11,%rax), %xmm6      # p[c]
    movsd 88(%r11,%rax), %xmm7      # p[c+1]
    movsd 144(%r11,%rax), %xmm8     # p[c+2]
    
    # Load u[c], gamma[c], u[c+1]
    movsd 8(%r11,%rax), %xmm9       # u[c]
    movsd 40(%r11,%rax), %xmm10     # gamma[c]
    movsd 64(%r11,%rax), %xmm11     # u[c+1]
    
    # d1 = |p[c+1] - p[c-1]|
    movsd %xmm7, %xmm0
    subsd %xmm5, %xmm0
    andpd .L_abs_mask(%rip), %xmm0
    
    # d2 = |p[c+2] - p[c-2]|
    movsd %xmm8, %xmm2
    subsd %xmm4, %xmm2
    andpd .L_abs_mask(%rip), %xmm2
    
    # b = d1 / max(d2, 1e-99)
    movsd .L_1em99(%rip), %xmm3
    maxsd %xmm3, %xmm2
    movsd %xmm0, %xmm1
    divsd %xmm2, %xmm1             # xmm1 = b
    
    # z = d1 / (gamma[c] * p[c])
    movsd %xmm10, %xmm2
    mulsd %xmm6, %xmm2
    movsd %xmm0, %xmm3
    divsd %xmm2, %xmm3             # xmm3 = z
    
    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd .L_085(%rip), %xmm2
    subsd %xmm1, %xmm2
    divsd .L_010(%rip), %xmm2
    maxsd .L_zero(%rip), %xmm2
    minsd .L_one(%rip), %xmm2      # xmm2 = a
    
    # g = 1
    movsd .L_one(%rip), %xmm4
    
    # if u[c+1] < u[c], compute g = max(a, min(1, (0.75-z)/0.50))
    movsd %xmm11, %xmm5
    subsd %xmm9, %xmm5
    comisd .L_zero(%rip), %xmm5
    jnl .L_skip_shock_reduce
    
    # u[c+1] < u[c], so compute new g
    movsd .L_075(%rip), %xmm4
    subsd %xmm3, %xmm4
    divsd .L_050(%rip), %xmm4
    minsd .L_one(%rip), %xmm4
    maxsd %xmm2, %xmm4
    
.L_skip_shock_reduce:
    # flat[c] = min(1, g)
    movsd %xmm4, %xmm0
    minsd .L_one(%rip), %xmm0
    
    # Store in flat array at index c+1
    movq %rbx, %rax
    addq $1, %rax
    movsd %xmm0, (%r13,%rax,8)
    
    incq %rbx
    jmp .L_flatten_loop
    
.L_flatten_done:
    
    # ===== STEP 2: Compute face states =====
    movq $-1, %rbx            # c = -1
    
.L_facestate_c_loop:
    cmpq -8(%rbp), %rbx
    jg .L_facestate_done
    
    xorq %rcx, %rcx           # k = 0
    
.L_facestate_k_loop:
    cmpq $7, %rcx
    jge .L_facestate_next_c
    
    # Get stencil base: (c+1)*56 + k*8 = (c+1)*56 + k*8
    movq %rbx, %rax
    addq $1, %rax
    imulq $56, %rax
    addq %rcx, %rax
    imulq $8, %rax
    movq -16(%rbp), %r11
    
    # Load stencil s0..s4
    movsd -112(%r11,%rax), %xmm0    # s0
    movsd -56(%r11,%rax), %xmm1     # s1
    movsd (%r11,%rax), %xmm2        # s2
    movsd 56(%r11,%rax), %xmm3      # s3
    movsd 112(%r11,%rax), %xmm4     # s4
    
    # Compute WENO interpolations
    # R1 = (2*s0 - 7*s1 + 11*s2)/6
    movsd %xmm0, %xmm5
    mulsd .L_2(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd .L_7(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd .L_11(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd .L_6(%rip), %xmm5         # R1 in xmm5
    
    # R2 = (-s1 + 5*s2 + 2*s3)/6
    movsd %xmm1, %xmm6
    negsd %xmm6
    movsd %xmm2, %xmm7
    mulsd .L_5(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    mulsd .L_2(%rip), %xmm7
    addsd %xmm7, %xmm6
    divsd .L_6(%rip), %xmm6         # R2 in xmm6
    
    # R3 = (2*s2 + 5*s3 - s4)/6
    movsd %xmm2, %xmm7
    mulsd .L_2(%rip), %xmm7
    movsd %xmm3, %xmm8
    mulsd .L_5(%rip), %xmm8
    addsd %xmm8, %xmm7
    subsd %xmm4, %xmm7
    divsd .L_6(%rip), %xmm7         # R3 in xmm7
    
    # L1 = (-s0 + 5*s1 + 2*s2)/6
    movsd %xmm0, %xmm8
    negsd %xmm8
    movsd %xmm1, %xmm9
    mulsd .L_5(%rip), %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm2, %xmm9
    mulsd .L_2(%rip), %xmm9
    addsd %xmm9, %xmm8
    divsd .L_6(%rip), %xmm8         # L1 in xmm8
    
    # L2 = (2*s1 + 5*s2 - s3)/6
    movsd %xmm1, %xmm9
    mulsd .L_2(%rip), %xmm9
    movsd %xmm2, %xmm10
    mulsd .L_5(%rip), %xmm10
    addsd %xmm10, %xmm9
    subsd %xmm3, %xmm9
    divsd .L_6(%rip), %xmm9         # L2 in xmm9
    
    # L3 = (11*s2 - 7*s3 + 2*s4)/6
    movsd %xmm2, %xmm10
    mulsd .L_11(%rip), %xmm10
    movsd %xmm3, %xmm11
    mulsd .L_7(%rip), %xmm11
    subsd %xmm11, %xmm10
    movsd %xmm4, %xmm11
    mulsd .L_2(%rip), %xmm11
    addsd %xmm11, %xmm10
    divsd .L_6(%rip), %xmm10        # L3 in xmm10
    
    # Smoothness indicators
    # b1 = 13/12*(s0-2*s1+s2)^2 + 0.25*(s0-4*s1+3*s2)^2
    movsd %xmm0, %xmm11
    subsd %xmm1, %xmm11
    subsd %xmm1, %xmm11
    addsd %xmm2, %xmm11
    movsd %xmm11, %xmm12
    mulsd %xmm11, %xmm12
    mulsd .L_1312(%rip), %xmm12
    
    movsd %xmm0, %xmm13
    subsd %xmm1, %xmm13
    subsd %xmm1, %xmm13
    subsd %xmm1, %xmm13
    subsd %xmm1, %xmm13
    addsd %xmm2, %xmm13
    addsd %xmm2, %xmm13
    addsd %xmm2, %xmm13
    movsd %xmm13, %xmm14
    mulsd %xmm13, %xmm14
    mulsd .L_025(%rip), %xmm14
    addsd %xmm14, %xmm12            # b1 in xmm12
    
    # b2 = 13/12*(s1-2*s2+s3)^2 + 0.25*(s1-s3)^2
    movsd %xmm1, %xmm13
    subsd %xmm2, %xmm13
    subsd %xmm2, %xmm13
    addsd %xmm3, %xmm13
    movsd %xmm13, %xmm14
    mulsd %xmm13, %xmm14
    mulsd .L_1312(%rip), %xmm14
    
    movsd %xmm1, %xmm11
    subsd %xmm3, %xmm11
    movsd %xmm11, %xmm13
    mulsd %xmm11, %xmm13
    mulsd .L_025(%rip), %xmm13
    addsd %xmm13, %xmm14            # b2 in xmm14
    
    # b3 = 13/12*(s2-2*s3+s4)^2 + 0.25*(3*s2-4*s3+s4)^2
    movsd %xmm2, %xmm11
    subsd %xmm3, %xmm11
    subsd %xmm3, %xmm11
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
    addsd %xmm15, %xmm13            # b3 in xmm13
    
    # tau = |b1 - b3|
    movsd %xmm12, %xmm11
    subsd %xmm13, %xmm11
    andpd .L_abs_mask(%rip), %xmm11 # tau in xmm11
    
    # Compute weights
    movsd .L_1em36(%rip), %xmm15
    
    # c1 = 1 + tau/(b1 + eps)
    movsd %xmm12, %xmm0
    addsd %xmm15, %xmm0
    movsd %xmm11, %xmm1
    divsd %xmm0, %xmm1
    addsd .L_one(%rip), %xmm1       # c1 in xmm1
    
    # c2 = 1 + tau/(b2 + eps)
    movsd %xmm14, %xmm0
    addsd %xmm15, %xmm0
    movsd %xmm11, %xmm3
    divsd %xmm0, %xmm3
    addsd .L_one(%rip), %xmm3       # c2 in xmm3
    
    # c3 = 1 + tau/(b3 + eps)
    movsd %xmm13, %xmm0
    addsd %xmm15, %xmm0
    movsd %xmm11, %xmm4
    divsd %xmm0, %xmm4
    addsd .L_one(%rip), %xmm4       # c3 in xmm4
    
    # Right weights: w_k = (0.1, 0.6, 0.3) * c_k
    movsd .L_01(%rip), %xmm0
    mulsd %xmm1, %xmm0              # w1 (unnormalized)
    movsd .L_06(%rip), %xmm2
    mulsd %xmm3, %xmm2              # w2 (unnormalized)
    movsd .L_03(%rip), %xmm6
    mulsd %xmm4, %xmm6              # w3 (unnormalized)
    
    # Normalize
    movsd %xmm0, %xmm7
    addsd %xmm2, %xmm7
    addsd %xmm6, %xmm7              # sum
    
    divsd %xmm7, %xmm0
    divsd %xmm7, %xmm2
    divsd %xmm7, %xmm6
    
    # r = w1*R1 + w2*R2 + w3*R3
    movsd %xmm5, %xmm8
    mulsd %xmm0, %xmm8
    movsd %xmm6, %xmm9
    mulsd %xmm2, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm7, %xmm9
    mulsd %xmm6, %xmm9
    addsd %xmm9, %xmm8              # r in xmm8
    
    # Left weights: w_k = (0.3, 0.6, 0.1) * c_k
    movsd .L_03(%rip), %xmm0
    mulsd %xmm1, %xmm0
    movsd .L_06(%rip), %xmm2
    mulsd %xmm3, %xmm2
    movsd .L_01(%rip), %xmm6
    mulsd %xmm4, %xmm6
    
    # Normalize
    movsd %xmm0, %xmm7
    addsd %xmm2, %xmm7
    addsd %xmm6, %xmm7
    
    divsd %xmm7, %xmm0
    divsd %xmm7, %xmm2
    divsd %xmm7, %xmm6
    
    # l = w1*L1 + w2*L2 + w3*L3
    movsd %xmm8, %xmm9
    mulsd %xmm0, %xmm9
    movsd %xmm9, %xmm10
    mulsd %xmm2, %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm10, %xmm11
    mulsd %xmm6, %xmm11
    addsd %xmm11, %xmm9             # l in xmm9
    
    # Apply flattening coefficient
    movq %rbx, %rax
    addq $1, %rax
    movsd (%r13,%rax,8), %xmm11    # flat[c]
    
    movsd .L_one(%rip), %xmm12
    subsd %xmm11, %xmm12
    
    # l = flat[c]*l + (1-flat[c])*s2
    movsd %xmm9, %xmm13
    mulsd %xmm11, %xmm13
    movsd %xmm2, %xmm14
    mulsd %xmm12, %xmm14
    addsd %xmm14, %xmm13
    movsd %xmm13, %xmm9
    
    # r = flat[c]*r + (1-flat[c])*s2
    movsd %xmm8, %xmm13
    mulsd %xmm11, %xmm13
    movsd %xmm2, %xmm14
    mulsd %xmm12, %xmm14
    addsd %xmm14, %xmm13
    movsd %xmm13, %xmm8
    
    # Monotonicity: if (r-s2)*(s2-l) <= 0: l=s2, r=s2
    movsd %xmm8, %xmm13
    subsd %xmm2, %xmm13
    movsd %xmm2, %xmm14
    subsd %xmm9, %xmm14
    mulsd %xmm13, %xmm14
    
    comisd .L_zero(%rip), %xmm14
    jnl .L_skip_monotonic_fix
    movsd %xmm2, %xmm9
    movsd %xmm2, %xmm8
.L_skip_monotonic_fix:
    
    # Store face states at indices c+1
    movq %rbx, %rax
    addq $1, %rax
    imulq $56, %rax
    addq %rcx, %rax
    imulq $8, %rax
    
    movsd %xmm9, (%r14,%rax)        # left[c][k]
    movsd %xmm8, (%r15,%rax)        # right[c][k]
    
    # Apply density constraint
    cmpq $0, %rcx
    jne .L_skip_density_bounds
    movsd -48(%rbp), %xmm11
    maxsd %xmm11, %xmm9
    maxsd %xmm11, %xmm8
    movsd %xmm9, (%r14,%rax)
    movsd %xmm8, (%r15,%rax)
.L_skip_density_bounds:
    
    # Apply pressure constraint
    cmpq $4, %rcx
    jne .L_skip_pressure_bounds
    movsd -56(%rbp), %xmm11
    maxsd %xmm11, %xmm9
    maxsd %xmm11, %xmm8
    movsd %xmm9, (%r14,%rax)
    movsd %xmm8, (%r15,%rax)
.L_skip_pressure_bounds:
    
    incq %rcx
    jmp .L_facestate_k_loop
    
.L_facestate_next_c:
    incq %rbx
    jmp .L_facestate_c_loop
    
.L_facestate_done:
    
    # ===== STEP 3: Riemann flux computation =====
    xorq %rsi, %rsi             # f = 0
    
.L_riemann_loop:
    cmpq -8(%rbp), %rsi
    jg .L_riemann_done
    
    # Load L state from right[f-1]
    movq %rsi, %rax
    subq $1, %rax
    imulq $56, %rax
    
    movsd (%r15,%rax), %xmm0        # rho_L
    movsd 8(%r15,%rax), %xmm1       # u_L
    movsd 16(%r15,%rax), %xmm2      # v_L
    movsd 24(%r15,%rax), %xmm3      # w_L
    movsd 32(%r15,%rax), %xmm4      # p_L
    movsd 40(%r15,%rax), %xmm5      # gamma_L
    movsd 48(%r15,%rax), %xmm6      # re_L
    
    # Load R state from left[f]
    movq %rsi, %rax
    imulq $56, %rax
    
    movsd (%r14,%rax), %xmm7        # rho_R
    movsd 8(%r14,%rax), %xmm8       # u_R
    movsd 16(%r14,%rax), %xmm9      # v_R
    movsd 24(%r14,%rax), %xmm10     # w_R
    movsd 32(%r14,%rax), %xmm11     # p_R
    movsd 40(%r14,%rax), %xmm12     # gamma_R
    movsd 48(%r14,%rax), %xmm13     # re_R
    
    # Check tiny threshold
    movsd -40(%rbp), %xmm14
    minsd %xmm7, %xmm0
    minsd %xmm4, %xmm0
    minsd %xmm11, %xmm0
    
    comisd %xmm14, %xmm0
    jnl .L_compute_riemann
    
    # Store zero flux
    movq %rsi, %rax
    imulq $40, %rax
    addq %r12, %rax
    movsd .L_zero(%rip), %xmm0
    movsd %xmm0, (%rax)
    movsd %xmm0, 8(%rax)
    movsd %xmm0, 16(%rax)
    movsd %xmm0, 24(%rax)
    movsd %xmm0, 32(%rax)
    jmp .L_riemann_next
    
.L_compute_riemann:
    # Compute sound speeds
    movsd %xmm5, %xmm14
    mulsd %xmm4, %xmm14
    divsd %xmm0, %xmm14
    sqrtsd %xmm14, %xmm14           # c_L
    
    movsd %xmm12, %xmm15
    mulsd %xmm11, %xmm15
    divsd %xmm7, %xmm15
    sqrtsd %xmm15, %xmm15           # c_R
    
    # For now, store zero flux (simplified HLLC not fully implemented)
    movq %rsi, %rax
    imulq $40, %rax
    addq %r12, %rax
    movsd .L_zero(%rip), %xmm0
    movsd %xmm0, (%rax)
    movsd %xmm0, 8(%rax)
    movsd %xmm0, 16(%rax)
    movsd %xmm0, 24(%rax)
    movsd %xmm0, 32(%rax)
    
.L_riemann_next:
    incq %rsi
    jmp .L_riemann_loop
    
.L_riemann_done:
    
    # ===== STEP 4: Artificial viscosity =====
    # (Not fully implemented in this version)
    
    # Restore stack and return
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
.L_2:         .double 2.0
.L_3:         .double 3.0
.L_4:         .double 4.0
.L_5:         .double 5.0
.L_6:         .double 6.0
.L_7:         .double 7.0
.L_11:        .double 11.0
.L_01:        .double 0.1
.L_025:       .double 0.25
.L_03:        .double 0.3
.L_06:        .double 0.6
.L_010:       .double 0.10
.L_050:       .double 0.50
.L_075:       .double 0.75
.L_085:       .double 0.85
.L_1312:      .double 1.08333333333
.L_1em99:     .double 1.0e-99
.L_1em36:     .double 1.0e-36
.L_abs_mask:  .quad 0x7FFFFFFFFFFFFFFF
              .quad 0x7FFFFFFFFFFFFFFF
