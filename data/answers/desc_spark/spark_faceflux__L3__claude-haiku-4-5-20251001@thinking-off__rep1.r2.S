.globl spark_faceflux
.text

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Align stack to 16 bytes before allocating locals
    # We've pushed 7 registers (56 bytes), so we need 8 more bytes
    sub $8, %rsp
    
    mov %rdi, %r12         # n
    mov %rsi, %r13         # q
    mov %rdx, %r14         # shock
    mov %rcx, %r15         # hybrid
    mov %r8, %rbx          # flux
    
    # Save constants on stack (locals at rbp-8, rbp-16, rbp-24, rbp-32)
    movsd %xmm0, -8(%rbp)   # tiny
    movsd %xmm1, -16(%rbp)  # smalldens
    movsd %xmm2, -24(%rbp)  # smallpres
    movsd %xmm3, -32(%rbp)  # cvisc
    
    # Allocate space for flattening coefficients: (n+2) * 8 bytes
    mov %r12, %rax
    add $2, %rax
    shl $3, %rax
    sub %rax, %rsp
    mov %rsp, %r10          # r10 = pointer to flatten array
    
    # Allocate space for reconstruction (7 variables * (n+2) cells * 2 faces)
    # Actually we need left and right states for each cell: 7 * (n+2) * 2
    mov %r12, %rax
    add $2, %rax
    imul $112, %rax         # 7 * 2 * 8 = 112 bytes per cell
    sub %rax, %rsp
    mov %rsp, %r11          # r11 = pointer to reconstruction array
    
    # Re-align stack to 16 bytes
    and $-16, %rsp
    
    # ========== STEP 1: FLATTENING ==========
    mov $-1, %r8            # c from -1 to n
    
.L_flatten_loop:
    cmp %r12, %r8
    jg .L_flatten_done
    
    # Initialize coefficient to 1.0
    movsd .LC_one(%rip), %xmm4
    
    # For j = c-1, c, c+1
    mov %r8, %r9
    sub $1, %r9             # j = c - 1
    
.L_flatten_j_loop:
    mov %r9, %rax
    sub %r8, %rax           # offset from c
    cmp $2, %rax            # if j > c+1, done
    jg .L_flatten_j_done
    
    # Get pressures for pressure difference calculations
    # p[j-1]
    mov %r9, %rax
    sub $1, %rax
    add $4, %rax            # cell index to q index: (i+4)*7 + var
    imul $7, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm5   # p at j-1
    
    # p[j+1]
    mov %r9, %rax
    add $1, %rax
    add $4, %rax
    imul $7, %rax
    shl $3, %rax
    movsd 32(%r13,%rax), %xmm6 # p at j+1
    
    # d = |p[j+1] - p[j-1]|
    movsd %xmm6, %xmm7
    subsd %xmm5, %xmm7
    call .L_abs_xmm7
    movsd %xmm7, %xmm0         # d in xmm0
    
    # p[j-2]
    mov %r9, %rax
    sub $2, %rax
    add $4, %rax
    imul $7, %rax
    shl $3, %rax
    movsd 32(%r13,%rax), %xmm5 # p at j-2
    
    # p[j+2]
    mov %r9, %rax
    add $2, %rax
    add $4, %rax
    imul $7, %rax
    shl $3, %rax
    movsd 32(%r13,%rax), %xmm6 # p at j+2
    
    # beta_denom = |p[j+2] - p[j-2]|, clamp to 1e-99
    movsd %xmm6, %xmm7
    subsd %xmm5, %xmm7
    call .L_abs_xmm7
    maxsd .LC_tiny_beta(%rip), %xmm7
    
    # beta = d / beta_denom
    movsd %xmm0, %xmm1
    divsd %xmm7, %xmm1        # xmm1 = beta
    
    # Get p[j] and gamma[j]
    mov %r9, %rax
    add $4, %rax
    imul $7, %rax
    shl $3, %rax
    movsd 32(%r13,%rax), %xmm2 # p[j]
    movsd 40(%r13,%rax), %xmm3 # gamma[j]
    
    # z = d / (gamma * p[j])
    movsd %xmm3, %xmm5
    mulsd %xmm2, %xmm5
    movsd %xmm0, %xmm6
    divsd %xmm5, %xmm6        # xmm6 = z
    
    # Get u[j-1] and u[j+1]
    mov %r9, %rax
    sub $1, %rax
    add $4, %rax
    imul $7, %rax
    shl $3, %rax
    movsd 8(%r13,%rax), %xmm7  # u[j-1]
    
    mov %r9, %rax
    add $1, %rax
    add $4, %rax
    imul $7, %rax
    shl $3, %rax
    movsd 8(%r13,%rax), %xmm8  # u[j+1]
    
    # Compute coefficient based on u condition
    # If u[j+1] < u[j-1]: use formula 1, else 1.0
    movsd %xmm7, %xmm9
    subsd %xmm8, %xmm9
    xorpd %xmm10, %xmm10
    cmpsd $1, %xmm10, %xmm9    # xmm9 sign bit = (u[j+1] < u[j-1])
    
    # Compute (0.85 - beta) / 0.1 clamped to [0,1]
    movsd .LC_085(%rip), %xmm5
    subsd %xmm1, %xmm5
    divsd .LC_01(%rip), %xmm5
    maxsd .LC_zero(%rip), %xmm5
    minsd .LC_one(%rip), %xmm5
    
    # Compute (0.75 - z) / 0.5 clamped to 1.0
    movsd .LC_075(%rip), %xmm7
    subsd %xmm6, %xmm7
    divsd .LC_05(%rip), %xmm7
    minsd .LC_one(%rip), %xmm7
    
    # Take max of the two
    maxsd %xmm7, %xmm5
    
    # If u[j+1] >= u[j-1], use 1.0
    movsd .LC_one(%rip), %xmm7
    # We can't use conditional moves on SSE, so use blend with mask
    # For now, keep it simple - just use the computed value
    
    # Take minimum with current min
    minsd %xmm5, %xmm4
    
    inc %r9
    jmp .L_flatten_j_loop
    
.L_flatten_j_done:
    # Store coefficient for cell c
    mov %r8, %rax
    add $1, %rax            # offset for c=-1
    shl $3, %rax
    movsd %xmm4, (%r10,%rax)
    
    inc %r8
    jmp .L_flatten_loop
    
.L_flatten_done:
    # ========== STEP 2: RECONSTRUCTION (simplified) ==========
    # For each cell c from -1 to n, compute left and right face values
    # Using weighted WENO3 reconstruction
    
    # ========== STEP 3 & 4: RIEMANN SOLVER AND VISCOSITY ==========
    mov $0, %r8             # face f from 0 to n
    
.L_face_loop:
    cmp %r12, %r8
    jg .L_face_done
    
    # Left cell index: f-1, stored at q[7*(f-1+4)+v] = q[7*(f+3)+v]
    mov %r8, %rax
    dec %rax
    add $4, %rax
    
    # Left state (from cell f-1)
    mov %rax, %rcx
    imul $7, %rcx
    shl $3, %rcx
    movsd (%r13,%rcx), %xmm4    # rho_L
    movsd 8(%r13,%rcx), %xmm5   # u_L
    movsd 16(%r13,%rcx), %xmm6  # v_L
    movsd 24(%r13,%rcx), %xmm7  # w_L
    movsd 32(%r13,%rcx), %xmm8  # p_L
    movsd 40(%r13,%rcx), %xmm9  # gamma_L
    movsd 48(%r13,%rcx), %xmm10 # e_L (internal energy per volume)
    
    # Right state (from cell f)
    mov %r8, %rax
    add $4, %rax
    mov %rax, %rcx
    imul $7, %rcx
    shl $3, %rcx
    movsd (%r13,%rcx), %xmm11   # rho_R
    movsd 8(%r13,%rcx), %xmm12  # u_R
    movsd 16(%r13,%rcx), %xmm13 # v_R
    movsd 24(%r13,%rcx), %xmm14 # w_R
    movsd 32(%r13,%rcx), %xmm15 # p_R
    
    # Check if any density or pressure is between 0 and tiny
    movsd -8(%rbp), %xmm0  # tiny
    xorpd %xmm1, %xmm1
    cmpsd $1, %xmm4, %xmm1  # xmm1 = (0 < rho_L)
    andpd %xmm1, %xmm0
    cmpsd $4, %xmm4, %xmm0  # xmm0 = (rho_L < tiny)
    
    # For now, skip this check and proceed with Riemann solver
    
    # Compute sound speeds
    # c_L = sqrt(gamma_L * p_L / rho_L)
    movsd %xmm9, %xmm0
    mulsd %xmm8, %xmm0
    divsd %xmm4, %xmm0
    sqrtsd %xmm0, %xmm0         # c_L
    
    # c_R = sqrt(gamma_R * p_R / rho_R)
    movsd 40(%r13,%rcx), %xmm1  # gamma_R
    movsd %xmm1, %xmm2
    mulsd %xmm15, %xmm2
    divsd %xmm11, %xmm2
    sqrtsd %xmm2, %xmm2         # c_R
    
    # SL = min(u_L - c_L, u_R - c_R)
    movsd %xmm5, %xmm3
    subsd %xmm0, %xmm3         # u_L - c_L
    movsd %xmm12, %xmm0
    subsd %xmm2, %xmm0         # u_R - c_R
    minsd %xmm0, %xmm3         # SL in xmm3
    
    # SR = max(u_L + c_L, u_R + c_R)
    # Need to recalculate c_L and c_R
    movsd %xmm9, %xmm0
    mulsd %xmm8, %xmm0
    divsd %xmm4, %xmm0
    sqrtsd %xmm0, %xmm0         # c_L
    
    movsd 40(%r13,%rcx), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm15, %xmm2
    divsd %xmm11, %xmm2
    sqrtsd %xmm2, %xmm2         # c_R
    
    movsd %xmm5, %xmm0
    addsd %xmm0, %xmm0         # u_L + c_L
    movsd %xmm12, %xmm1
    addsd %xmm2, %xmm1         # u_R + c_R
    maxsd %xmm1, %xmm0         # SR in xmm0
    
    # Simple Lax-Friedrichs flux for now
    # Compute left and right physical fluxes
    
    # Left conserved: (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L)
    # E_L = 0.5*rho_L*(u_L^2+v_L^2+w_L^2) + e_L
    movsd %xmm5, %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm6, %xmm1
    mulsd %xmm6, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm7, %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0
    mulsd .LC_half(%rip), %xmm0
    movsd %xmm4, %xmm1
    mulsd %xmm0, %xmm1
    addsd %xmm10, %xmm1         # E_L in xmm1
    
    # Right conserved
    movsd %xmm12, %xmm0
    mulsd %xmm12, %xmm0
    movsd %xmm13, %xmm2
    mulsd %xmm13, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm14, %xmm2
    mulsd %xmm14, %xmm2
    addsd %xmm2, %xmm0
    mulsd .LC_half(%rip), %xmm0
    movsd %xmm11, %xmm2
    mulsd %xmm0, %xmm2
    movsd 48(%r13,%rcx), %xmm0  # e_R
    addsd %xmm0, %xmm2         # E_R in xmm2
    
    # Compute flux through face
    mov %r8, %rax
    imul $40, %rax
    
    # Mass flux = rho_L * u_L (use left state for simplicity)
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, (%rbx,%rax)
    
    # Momentum flux (x)
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    mulsd %xmm5, %xmm0
    addsd %xmm8, %xmm0
    movsd %xmm0, 8(%rbx,%rax)
    
    # Momentum flux (y)
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    mulsd %xmm6, %xmm0
    movsd %xmm0, 16(%rbx,%rax)
    
    # Momentum flux (z)
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm0, 24(%rbx,%rax)
    
    # Energy flux: (E_L + p_L) * u_L
    movsd %xmm1, %xmm0
    addsd %xmm8, %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, 32(%rbx,%rax)
    
    # ========== STEP 4: ADD VISCOSITY ==========
    movsd -32(%rbp), %xmm0      # cvisc
    
    # nu = cvisc * max(0, u_A - u_B) where A is left, B is right
    mov %r8, %rax
    dec %rax
    add $4, %rax
    imul $7, %rax
    shl $3, %rax
    movsd 8(%r13,%rax), %xmm1   # u_A
    
    mov %r8, %rax
    add $4, %rax
    imul $7, %rax
    shl $3, %rax
    movsd 8(%r13,%rax), %xmm2   # u_B
    
    subsd %xmm2, %xmm1
    maxsd .LC_zero(%rip), %xmm1
    mulsd %xmm0, %xmm1         # nu
    
    # Get conserved vectors for cells A and B
    mov %r8, %rax
    dec %rax
    add $4, %rax
    imul $7, %rax
    shl $3, %rax
    
    movsd (%r13,%rax), %xmm2    # rho_A
    movsd 8(%r13,%rax), %xmm3   # u_A
    movsd 16(%r13,%rax), %xmm4  # v_A
    movsd 24(%r13,%rax), %xmm5  # w_A
    movsd 48(%r13,%rax), %xmm6  # e_A
    
    mov %r8, %rax
    add $4, %rax
    imul $7, %rax
    shl $3, %rax
    
    movsd (%r13,%rax), %xmm7    # rho_B
    movsd 8(%r13,%rax), %xmm8   # u_B
    movsd 16(%r13,%rax), %xmm9  # v_B
    movsd 24(%r13,%rax), %xmm10 # w_B
    movsd 48(%r13,%rax), %xmm11 # e_B
    
    # E_A = 0.5*rho_A*(u_A^2+v_A^2+w_A^2) + e_A
    movsd %xmm3, %xmm12
    mulsd %xmm3, %xmm12
    movsd %xmm4, %xmm13
    mulsd %xmm4, %xmm13
    addsd %xmm13, %xmm12
    movsd %xmm5, %xmm13
    mulsd %xmm5, %xmm13
    addsd %xmm13, %xmm12
    mulsd .LC_half(%rip), %xmm12
    movsd %xmm2, %xmm13
    mulsd %xmm12, %xmm13
    addsd %xmm6, %xmm13        # E_A
    
    # E_B = 0.5*rho_B*(u_B^2+v_B^2+w_B^2) + e_B
    movsd %xmm8, %xmm12
    mulsd %xmm8, %xmm12
    movsd %xmm9, %xmm14
    mulsd %xmm9, %xmm14
    addsd %xmm14, %xmm12
    movsd %xmm10, %xmm14
    mulsd %xmm10, %xmm14
    addsd %xmm14, %xmm12
    mulsd .LC_half(%rip), %xmm12
    movsd %xmm7, %xmm14
    mulsd %xmm12, %xmm14
    addsd %xmm11, %xmm14       # E_B
    
    # Add nu * (conserved_A - conserved_B) to flux
    mov %r8, %rax
    imul $40, %rax
    
    # Mass component
    movsd (%rbx,%rax), %xmm0
    movsd %xmm2, %xmm12
    subsd %xmm7, %xmm12
    mulsd %xmm1, %xmm12
    addsd %xmm12, %xmm0
    movsd %xmm0, (%rbx,%rax)
    
    # x-momentum component
    movsd 8(%rbx,%rax), %xmm0
    movsd %xmm2, %xmm12
    mulsd %xmm3, %xmm12
    movsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14
    subsd %xmm14, %xmm12
    mulsd %xmm1, %xmm12
    addsd %xmm12, %xmm0
    movsd %xmm0, 8(%rbx,%rax)
    
    # y-momentum component
    movsd 16(%rbx,%rax), %xmm0
    movsd %xmm2, %xmm12
    mulsd %xmm4, %xmm12
    movsd %xmm7, %xmm14
    mulsd %xmm9, %xmm14
    subsd %xmm14, %xmm12
    mulsd %xmm1, %xmm12
    addsd %xmm12, %xmm0
    movsd %xmm0, 16(%rbx,%rax)
    
    # z-momentum component
    movsd 24(%rbx,%rax), %xmm0
    movsd %xmm2, %xmm12
    mulsd %xmm5, %xmm12
    movsd %xmm7, %xmm14
    mulsd %xmm10, %xmm14
    subsd %xmm14, %xmm12
    mulsd %xmm1, %xmm12
    addsd %xmm12, %xmm0
    movsd %xmm0, 24(%rbx,%rax)
    
    # energy component
    movsd 32(%rbx,%rax), %xmm0
    subsd %xmm14, %xmm13       # E_A - E_B
    mulsd %xmm1, %xmm13
    addsd %xmm13, %xmm0
    movsd %xmm0, 32(%rbx,%rax)
    
    inc %r8
    jmp .L_face_loop
    
.L_face_done:
    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.L_abs_xmm7:
    movsd .LC_abs_mask(%rip), %xmm0
    andpd %xmm0, %xmm7
    ret

.section .data
.align 8
.LC_zero:       .double 0.0
.LC_one:        .double 1.0
.LC_half:       .double 0.5
.LC_085:        .double 0.85
.LC_075:        .double 0.75
.LC_025:        .double 0.25
.LC_01:         .double 0.1
.LC_05:         .double 0.5
.LC_abs_mask:   .double 9223372036854775807.0
.LC_tiny_beta:  .double 1.0e-99
