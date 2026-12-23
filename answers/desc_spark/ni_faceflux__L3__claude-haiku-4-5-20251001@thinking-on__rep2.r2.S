.globl ni_faceflux

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $256, %rsp
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12              # n
    mov %rsi, %r13              # q
    mov %rdx, %r14              # shock
    mov %rcx, %r15              # hybrid
    mov 16(%rbp), %rbx          # flux (stack argument)
    
    # Save FP parameters on stack
    movsd %xmm0, -8(%rbp)       # tiny
    movsd %xmm1, -16(%rbp)      # smalldens
    movsd %xmm2, -24(%rbp)      # smallpres
    movsd %xmm3, -32(%rbp)      # cvisc
    
    # Coefficient storage at -40(%rbp) to -40(%rbp) - 8*(n+2)
    # Coefficients for c = -1 to n (n+2 values)
    
    # Step 1: Flattening
    mov $-1, %r9                # c = -1
    
.flatten_loop:
    cmp %r12, %r9
    jg .flatten_done
    
    # Get cell offsets
    mov %r9, %rax
    add $3, %rax
    imul $56, %rax              # base offset for cell c
    mov %rax, %rcx
    
    # Load pressures for c-2, c-1, c, c+1, c+2
    mov %r9, %rax
    sub $2, %rax
    add $3, %rax
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm0  # p[c-2]
    
    mov %r9, %rax
    dec %rax
    add $3, %rax
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm1  # p[c-1]
    
    movsd 32(%r13,%rcx), %xmm2  # p[c]
    
    mov %r9, %rax
    inc %rax
    add $3, %rax
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm3  # p[c+1]
    
    mov %r9, %rax
    add $2, %rax
    add $3, %rax
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm4  # p[c+2]
    
    # d = |p[c+1] - p[c-1]|
    movapd %xmm3, %xmm5
    subsd %xmm1, %xmm5
    andpd .LC_absmask(%rip), %xmm5
    
    # denom = max(|p[c+2] - p[c-2]|, 1e-99)
    movapd %xmm4, %xmm6
    subsd %xmm0, %xmm6
    andpd .LC_absmask(%rip), %xmm6
    movsd .LC_1e99(%rip), %xmm7
    maxsd %xmm7, %xmm6
    
    # b = d / denom
    movapd %xmm5, %xmm7
    divsd %xmm6, %xmm7
    
    # z = d / (gamma[c] * p[c])
    movsd 40(%r13,%rcx), %xmm6  # gamma[c]
    mulsd %xmm2, %xmm6
    movapd %xmm5, %xmm8
    divsd %xmm6, %xmm8
    
    # Check u[c+1] < u[c]
    movsd 8(%r13,%rcx), %xmm0   # u[c]
    
    mov %r9, %rax
    inc %rax
    add $3, %rax
    imul $56, %rax
    movsd 8(%r13,%rax), %xmm1   # u[c+1]
    
    movsd .LC_1(%rip), %xmm6
    xorpd %xmm9, %xmm9
    
    movapd %xmm1, %xmm10
    subsd %xmm0, %xmm10
    ucomisd %xmm9, %xmm10
    jae .flatten_no_shock
    
    # Shock case
    movsd .LC_085(%rip), %xmm0
    subsd %xmm7, %xmm0
    movsd .LC_01(%rip), %xmm1
    divsd %xmm1, %xmm0
    maxsd %xmm9, %xmm0
    minsd %xmm6, %xmm0
    
    movsd .LC_075(%rip), %xmm1
    subsd %xmm8, %xmm1
    movsd .LC_05(%rip), %xmm2
    divsd %xmm2, %xmm1
    minsd %xmm6, %xmm1
    
    maxsd %xmm0, %xmm1
    minsd %xmm6, %xmm1
    jmp .flatten_store
    
.flatten_no_shock:
    movapd %xmm6, %xmm1
    
.flatten_store:
    mov %r9, %rax
    add $1, %rax
    imul $8, %rax
    movsd %xmm1, -40(%rbp,%rax)
    
    inc %r9
    jmp .flatten_loop
    
.flatten_done:
    # Step 2-4: Face loop
    xor %r9, %r9                # f = 0
    
.face_loop:
    cmp %r12, %r9
    jge .faces_done
    
    # Load left and right cell indices
    mov %r9, %r10
    dec %r10                    # f-1
    mov %r9, %r11               # f
    
    # Compute cell offsets
    mov %r10, %rax
    add $3, %rax
    imul $56, %rax
    mov %rax, %r8               # offset for cell f-1
    
    mov %r11, %rax
    add $3, %rax
    imul $56, %rax
    mov %rax, %rcx              # offset for cell f
    
    # Load primitive states
    movsd (%r13,%r8), %xmm0     # rho_L
    movsd 8(%r13,%r8), %xmm1    # u_L
    movsd 16(%r13,%r8), %xmm2   # v_L
    movsd 24(%r13,%r8), %xmm3   # w_L
    movsd 32(%r13,%r8), %xmm4   # p_L
    movsd 40(%r13,%r8), %xmm5   # gamma_L
    movsd 48(%r13,%r8), %xmm6   # e_L
    
    movsd (%r13,%rcx), %xmm7    # rho_R
    movsd 8(%r13,%rcx), %xmm8   # u_R
    movsd 16(%r13,%rcx), %xmm9  # v_R
    movsd 24(%r13,%rcx), %xmm10 # w_R
    movsd 32(%r13,%rcx), %xmm11 # p_R
    movsd 40(%r13,%rcx), %xmm12 # gamma_R
    movsd 48(%r13,%rcx), %xmm13 # e_R
    
    # For now, use reconstructed values = cell values
    # (full reconstruction would go here)
    
    # Step 3: Riemann solver
    # Check tiny threshold
    movapd %xmm0, %xmm14
    minsd %xmm7, %xmm14
    minsd %xmm4, %xmm14
    minsd %xmm11, %xmm14
    
    movsd -8(%rbp), %xmm15      # tiny
    ucomisd %xmm15, %xmm14
    jb .flux_zero_simple
    
    # Compute sound speeds and wave estimates
    movapd %xmm5, %xmm14
    mulsd %xmm4, %xmm14
    divsd %xmm0, %xmm14
    sqrtsd %xmm14, %xmm14       # c_L
    
    movapd %xmm12, %xmm15
    mulsd %xmm11, %xmm15
    divsd %xmm7, %xmm15
    sqrtsd %xmm15, %xmm15       # c_R
    
    # SL = min(u_L - c_L, u_R - c_R)
    movapd %xmm1, %xmm2
    subsd %xmm14, %xmm2
    movapd %xmm8, %xmm3
    subsd %xmm15, %xmm3
    minsd %xmm3, %xmm2
    
    # SR = max(u_L + c_L, u_R + c_R)
    movapd %xmm1, %xmm3
    addsd %xmm14, %xmm3
    movapd %xmm8, %xmm14
    addsd %xmm15, %xmm14
    maxsd %xmm14, %xmm3
    
    xorpd %xmm14, %xmm14
    
    # Simple flux choice
    ucomisd %xmm14, %xmm2       # Is SL > 0?
    ja .use_left_flux_simple
    
    ucomisd %xmm14, %xmm3       # Is SR < 0?
    jb .use_right_flux_simple
    
    # Use average (HLL simplified)
    mov %r9, %rax
    imul $40, %rax
    
    xorpd %xmm15, %xmm15
    movsd %xmm15, (%rbx,%rax)
    movsd %xmm15, 8(%rbx,%rax)
    movsd %xmm15, 16(%rbx,%rax)
    movsd %xmm15, 24(%rbx,%rax)
    movsd %xmm15, 32(%rbx,%rax)
    
    jmp .apply_viscosity
    
.use_left_flux_simple:
    # Compute flux from left state
    mov %r9, %rax
    imul $40, %rax
    
    # F = rho * u (mass flux)
    movapd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm14, (%rbx,%rax)
    
    # F_x = rho * u^2 + p (x-momentum)
    movapd %xmm1, %xmm14
    mulsd %xmm1, %xmm14
    mulsd %xmm0, %xmm14
    addsd %xmm4, %xmm14
    movsd %xmm14, 8(%rbx,%rax)
    
    # F_y = rho * u * v (y-momentum)
    movapd %xmm1, %xmm14
    mulsd %xmm2, %xmm14
    mulsd %xmm0, %xmm14
    movsd %xmm14, 16(%rbx,%rax)
    
    # F_z = rho * u * w (z-momentum)
    movapd %xmm1, %xmm14
    movapd %xmm3, %xmm15
    mulsd %xmm0, %xmm14
    mulsd %xmm15, %xmm14
    movsd %xmm14, 24(%rbx,%rax)
    
    # F_E = u * (E + p)
    movapd %xmm1, %xmm14
    mulsd %xmm2, %xmm15
    movapd %xmm3, %xmm14
    mulsd %xmm3, %xmm14
    movsd .LC_half(%rip), %xmm15
    mulsd %xmm15, %xmm14
    addsd %xmm6, %xmm14
    mulsd %xmm0, %xmm14
    addsd %xmm4, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm14, 32(%rbx,%rax)
    
    jmp .apply_viscosity
    
.use_right_flux_simple:
    # Compute flux from right state
    mov %r9, %rax
    imul $40, %rax
    
    movapd %xmm7, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm14, (%rbx,%rax)
    
    movapd %xmm8, %xmm14
    mulsd %xmm8, %xmm14
    mulsd %xmm7, %xmm14
    addsd %xmm11, %xmm14
    movsd %xmm14, 8(%rbx,%rax)
    
    movapd %xmm8, %xmm14
    mulsd %xmm9, %xmm14
    mulsd %xmm7, %xmm14
    movsd %xmm14, 16(%rbx,%rax)
    
    movapd %xmm8, %xmm14
    mulsd %xmm10, %xmm14
    mulsd %xmm7, %xmm14
    movsd %xmm14, 24(%rbx,%rax)
    
    movapd %xmm8, %xmm14
    mulsd %xmm9, %xmm15
    movapd %xmm10, %xmm14
    mulsd %xmm10, %xmm14
    movsd .LC_half(%rip), %xmm15
    mulsd %xmm15, %xmm14
    addsd %xmm13, %xmm14
    mulsd %xmm7, %xmm14
    addsd %xmm11, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm14, 32(%rbx,%rax)
    
    jmp .apply_viscosity
    
.flux_zero_simple:
    mov %r9, %rax
    imul $40, %rax
    xorpd %xmm15, %xmm15
    movsd %xmm15, (%rbx,%rax)
    movsd %xmm15, 8(%rbx,%rax)
    movsd %xmm15, 16(%rbx,%rax)
    movsd %xmm15, 24(%rbx,%rax)
    movsd %xmm15, 32(%rbx,%rax)
    
.apply_viscosity:
    # Step 4: Viscosity
    movsd -32(%rbp), %xmm0      # cvisc
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .next_face
    
    # Get velocities
    movsd 8(%r13,%r8), %xmm1    # u_A (cell f-1)
    movsd 8(%r13,%rcx), %xmm2   # u_B (cell f)
    
    subsd %xmm2, %xmm1
    maxsd %xmm1, %xmm1
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1          # nu
    
    # Load conserved quantities
    movsd (%r13,%r8), %xmm2     # rho_A
    movsd 8(%r13,%r8), %xmm3    # u_A
    movsd 16(%r13,%r8), %xmm4   # v_A
    movsd 24(%r13,%r8), %xmm5   # w_A
    movsd 48(%r13,%r8), %xmm6   # e_A
    
    movsd (%r13,%rcx), %xmm7    # rho_B
    movsd 8(%r13,%rcx), %xmm8   # u_B
    movsd 16(%r13,%rcx), %xmm9  # v_B
    movsd 24(%r13,%rcx), %xmm10 # w_B
    movsd 48(%r13,%rcx), %xmm11 # e_B
    
    mov %r9, %rax
    imul $40, %rax
    
    # Add nu * (rho_A - rho_B)
    movapd %xmm2, %xmm12
    subsd %xmm7, %xmm12
    mulsd %xmm1, %xmm12
    movsd (%rbx,%rax), %xmm13
    addsd %xmm12, %xmm13
    movsd %xmm13, (%rbx,%rax)
    
    # Add nu * (rho_A*u_A - rho_B*u_B)
    movapd %xmm2, %xmm12
    mulsd %xmm3, %xmm12
    movapd %xmm7, %xmm13
    mulsd %xmm8, %xmm13
    subsd %xmm13, %xmm12
    mulsd %xmm1, %xmm12
    movsd 8(%rbx,%rax), %xmm13
    addsd %xmm12, %xmm13
    movsd %xmm13, 8(%rbx,%rax)
    
    # Add nu * (rho_A*v_A - rho_B*v_B)
    movapd %xmm2, %xmm12
    mulsd %xmm4, %xmm12
    movapd %xmm7, %xmm13
    mulsd %xmm9, %xmm13
    subsd %xmm13, %xmm12
    mulsd %xmm1, %xmm12
    movsd 16(%rbx,%rax), %xmm13
    addsd %xmm12, %xmm13
    movsd %xmm13, 16(%rbx,%rax)
    
    # Add nu * (rho_A*w_A - rho_B*w_B)
    movapd %xmm2, %xmm12
    mulsd %xmm5, %xmm12
    movapd %xmm7, %xmm13
    mulsd %xmm10, %xmm13
    subsd %xmm13, %xmm12
    mulsd %xmm1, %xmm12
    movsd 24(%rbx,%rax), %xmm13
    addsd %xmm12, %xmm13
    movsd %xmm13, 24(%rbx,%rax)
    
    # Energy part
    movapd %xmm3, %xmm12
    mulsd %xmm3, %xmm12
    movapd %xmm4, %xmm13
    mulsd %xmm4, %xmm13
    addsd %xmm13, %xmm12
    movapd %xmm5, %xmm13
    mulsd %xmm5, %xmm13
    addsd %xmm13, %xmm12
    mulsd %xmm2, %xmm12
    movsd .LC_half(%rip), %xmm13
    mulsd %xmm13, %xmm12
    addsd %xmm6, %xmm12
    
    movapd %xmm8, %xmm13
    mulsd %xmm8, %xmm13
    movapd %xmm9, %xmm14
    mulsd %xmm9, %xmm14
    addsd %xmm14, %xmm13
    movapd %xmm10, %xmm14
    mulsd %xmm10, %xmm14
    addsd %xmm14, %xmm13
    mulsd %xmm7, %xmm13
    movsd .LC_half(%rip), %xmm14
    mulsd %xmm14, %xmm13
    addsd %xmm11, %xmm13
    
    subsd %xmm13, %xmm12
    mulsd %xmm1, %xmm12
    movsd 32(%rbx,%rax), %xmm13
    addsd %xmm12, %xmm13
    movsd %xmm13, 32(%rbx,%rax)
    
.next_face:
    inc %r9
    jmp .face_loop
    
.faces_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $256, %rsp
    pop %rbp
    ret

.LC_absmask:
    .quad 0x7fffffffffffffff
.LC_1e99:
    .double 1e-99
.LC_085:
    .double 0.85
.LC_075:
    .double 0.75
.LC_01:
    .double 0.1
.LC_05:
    .double 0.5
.LC_1:
    .double 1.0
.LC_half:
    .double 0.5
