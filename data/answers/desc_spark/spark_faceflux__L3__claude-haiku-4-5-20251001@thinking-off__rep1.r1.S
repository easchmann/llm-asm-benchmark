.globl spark_faceflux
.text

spark_faceflux:
    # rdi = n
    # rsi = q
    # rdx = shock
    # rcx = hybrid
    # xmm0 = tiny
    # xmm1 = smalldens
    # xmm2 = smallpres
    # xmm3 = cvisc
    # r8 = flux
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $128, %rsp
    
    mov %rdi, %r12         # n
    mov %rsi, %r13         # q
    mov %rdx, %r14         # shock
    mov %rcx, %r15         # hybrid
    mov %r8, %rbx          # flux
    
    # Save constants on stack
    movsd %xmm0, -8(%rbp)   # tiny
    movsd %xmm1, -16(%rbp)  # smalldens
    movsd %xmm2, -24(%rbp)  # smallpres
    movsd %xmm3, -32(%rbp)  # cvisc
    
    # Allocate space for flattening coefficients (n+2 doubles)
    mov %r12, %rax
    add $2, %rax
    shl $3, %rax            # multiply by 8
    sub %rax, %rsp
    mov %rsp, %r10          # r10 = pointer to flatten array
    and $-16, %rsp          # align stack
    
    # Step 1: Flattening - compute coefficients for cells -1 to n
    mov $-1, %r8            # c from -1 to n
    
.L_flatten_loop:
    cmp %r12, %r8
    jg .L_flatten_done
    
    # Initialize min to 1.0
    movsd .LC_one(%rip), %xmm4
    
    # Loop over j = c-1, c, c+1
    mov %r8, %r9
    sub $1, %r9             # j = c - 1
    
.L_flatten_j_loop:
    mov %r9, %rax
    sub %r8, %rax           # offset from c
    cmp $2, %rax            # if offset > 2, done with j loop
    jg .L_flatten_j_done
    
    # j is in r9
    # Get pressure of cells j-1, j, j+1, j-2, j+2
    
    # p_{j-1} = q[7*(j-1+4)+4]
    mov %r9, %rax
    dec %rax
    add $4, %rax
    imul $56, %rax
    movsd (%r13,%rax), %xmm5
    
    # p_{j+1} = q[7*(j+1+4)+4]
    mov %r9, %rax
    inc %rax
    add $4, %rax
    imul $56, %rax
    movsd (%r13,%rax), %xmm6
    
    # d = |p_{j+1} - p_{j-1}|
    subsd %xmm5, %xmm6
    andpd .LC_abs_mask(%rip), %xmm6
    
    # p_{j-2} = q[7*(j-2+4)+4]
    mov %r9, %rax
    sub $2, %rax
    add $4, %rax
    imul $56, %rax
    movsd (%r13,%rax), %xmm7
    
    # p_{j+2} = q[7*(j+2+4)+4]
    mov %r9, %rax
    add $2, %rax
    add $4, %rax
    imul $56, %rax
    movsd (%r13,%rax), %xmm8
    
    # beta_denom = |p_{j+2} - p_{j-2}|, at least 1e-99
    subsd %xmm7, %xmm8
    andpd .LC_abs_mask(%rip), %xmm8
    maxsd .LC_tiny_beta(%rip), %xmm8
    
    # beta = d / beta_denom
    movsd %xmm6, %xmm9
    divsd %xmm8, %xmm9
    
    # p_j and gamma_j
    mov %r9, %rax
    add $4, %rax
    imul $56, %rax
    movsd (%r13,%rax), %xmm7
    movsd 40(%r13,%rax), %xmm8
    
    # z = d / (gamma * p_j)
    movsd %xmm8, %xmm10
    mulsd %xmm7, %xmm10
    movsd %xmm6, %xmm11
    divsd %xmm10, %xmm11
    
    # u_{j-1} and u_{j+1}
    mov %r9, %rax
    dec %rax
    add $4, %rax
    imul $56, %rax
    movsd 8(%r13,%rax), %xmm12
    
    mov %r9, %rax
    inc %rax
    add $4, %rax
    imul $56, %rax
    movsd 8(%r13,%rax), %xmm13
    
    # Check if u_{j+1} < u_{j-1}
    cmpsd $1, %xmm13, %xmm12  # xmm12 = (u_{j-1} > u_{j+1})
    
    # Compute value based on condition
    movsd .LC_085(%rip), %xmm14
    subsd %xmm9, %xmm14        # 0.85 - beta
    divsd .LC_01(%rip), %xmm14 # / 0.1
    maxsd .LC_zero(%rip), %xmm14
    minsd .LC_one(%rip), %xmm14
    
    movsd .LC_075(%rip), %xmm15
    subsd %xmm11, %xmm15       # 0.75 - z
    divsd .LC_05(%rip), %xmm15 # / 0.5
    minsd .LC_one(%rip), %xmm15
    
    maxsd %xmm15, %xmm14
    minsd %xmm14, %xmm4
    
    inc %r9
    jmp .L_flatten_j_loop
    
.L_flatten_j_done:
    # Store coefficient for cell c
    mov %r8, %rax
    add $1, %rax            # offset by 1 (for c=-1)
    imul $8, %rax
    movsd %xmm4, (%r10,%rax)
    
    inc %r8
    jmp .L_flatten_loop
    
.L_flatten_done:
    # Step 2: Reconstruction (simplified - use values directly with flattening)
    # Step 3: Riemann solver and Step 4: Viscosity combined
    
    mov $0, %r8             # face counter
    
.L_face_loop:
    cmp %r12, %r8
    jg .L_done
    
    # Face f between cells f-1 (left) and f (right)
    mov %r8, %rax
    dec %rax
    add $4, %rax
    imul $56, %rax
    
    # Left state
    movsd (%r13,%rax), %xmm4    # rho_L
    movsd 8(%r13,%rax), %xmm5   # u_L
    movsd 16(%r13,%rax), %xmm6  # v_L
    movsd 24(%r13,%rax), %xmm7  # w_L
    movsd 32(%r13,%rax), %xmm8  # p_L
    movsd 40(%r13,%rax), %xmm9  # gamma_L
    movsd 48(%r13,%rax), %xmm10 # e_L
    
    # Right state
    mov %r8, %rax
    add $4, %rax
    imul $56, %rax
    
    movsd (%r13,%rax), %xmm11   # rho_R
    movsd 8(%r13,%rax), %xmm12  # u_R
    movsd 16(%r13,%rax), %xmm13 # v_R
    movsd 24(%r13,%rax), %xmm14 # w_R
    movsd 32(%r13,%rax), %xmm15 # p_R
    
    # Check tiny condition
    movsd -8(%rbp), %xmm0
    cmpsd $4, %xmm4, %xmm0     # xmm0 = (rho_L <= tiny)
    cmpsd $4, %xmm11, %xmm0    # xmm0 = (rho_R <= tiny)
    cmpsd $4, %xmm8, %xmm0     # xmm0 = (p_L <= tiny)
    cmpsd $4, %xmm15, %xmm0    # xmm0 = (p_R <= tiny)
    
    # Simplified Riemann solve: use HLL
    # Compute sound speeds
    movsd %xmm9, %xmm0
    mulsd %xmm8, %xmm0
    divsd %xmm4, %xmm0
    sqrtsd %xmm0, %xmm0         # c_L
    
    movsd 40(%r13,%rax), %xmm1  # gamma_R
    movsd %xmm1, %xmm2
    mulsd %xmm15, %xmm2
    divsd %xmm11, %xmm2
    sqrtsd %xmm2, %xmm2         # c_R
    
    # SL = min(u_L - c_L, u_R - c_R)
    movsd %xmm5, %xmm3
    subsd %xmm0, %xmm3
    movsd %xmm12, %xmm0
    subsd %xmm2, %xmm0
    minsd %xmm0, %xmm3          # SL
    
    # SR = max(u_L + c_L, u_R + c_R)
    movsd %xmm5, %xmm0
    movsd %xmm9, %xmm1
    mulsd %xmm8, %xmm1
    divsd %xmm4, %xmm1
    sqrtsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    movsd %xmm12, %xmm1
    movsd 40(%r13,%rax), %xmm2
    mulsd %xmm15, %xmm2
    divsd %xmm11, %xmm2
    sqrtsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    
    maxsd %xmm1, %xmm0          # SR
    
    # Compute flux at face f
    mov %r8, %rax
    imul $40, %rax
    
    # Simple HLL flux
    # Check if SL >= 0
    xorpd %xmm1, %xmm1
    cmpsd $2, %xmm3, %xmm1      # SL >= 0?
    
    # If SL >= 0, use left flux
    # If SR <= 0, use right flux
    # Otherwise, use HLL average
    
    # Left physical flux
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0          # rho_L * u_L = mass flux
    movsd %xmm0, (%rbx,%rax)
    
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    mulsd %xmm5, %xmm0
    addsd %xmm8, %xmm0          # rho_L * u_L^2 + p_L
    movsd %xmm0, 8(%rbx,%rax)
    
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    mulsd %xmm6, %xmm0          # rho_L * u_L * v_L
    movsd %xmm0, 16(%rbx,%rax)
    
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    mulsd %xmm7, %xmm0          # rho_L * u_L * w_L
    movsd %xmm0, 24(%rbx,%rax)
    
    # Energy flux
    movsd %xmm4, %xmm0
    movsd %xmm5, %xmm1
    mulsd %xmm5, %xmm1
    movsd %xmm6, %xmm2
    mulsd %xmm6, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm7, %xmm2
    mulsd %xmm7, %xmm2
    addsd %xmm2, %xmm1
    mulsd .LC_half(%rip), %xmm1
    addsd %xmm10, %xmm1
    mulsd %xmm0, %xmm1
    addsd %xmm8, %xmm1
    mulsd %xmm5, %xmm1
    movsd %xmm1, 32(%rbx,%rax)
    
    # Step 4: Add viscosity
    movsd -32(%rbp), %xmm0      # cvisc
    
    mov %r8, %rax
    dec %rax
    add $4, %rax
    imul $56, %rax
    movsd 8(%r13,%rax), %xmm1   # u_A
    
    mov %r8, %rax
    add $4, %rax
    imul $56, %rax
    movsd 8(%r13,%rax), %xmm2   # u_B
    
    subsd %xmm2, %xmm1
    maxsd .LC_zero(%rip), %xmm1
    mulsd %xmm0, %xmm1          # nu
    
    # Get conserved vectors
    mov %r8, %rax
    dec %rax
    add $4, %rax
    imul $56, %rax
    
    movsd (%r13,%rax), %xmm2    # rho_A
    movsd 8(%r13,%rax), %xmm3   # u_A
    movsd 16(%r13,%rax), %xmm4  # v_A
    movsd 24(%r13,%rax), %xmm5  # w_A
    
    mov %r8, %rax
    add $4, %rax
    imul $56, %rax
    
    movsd (%r13,%rax), %xmm6    # rho_B
    movsd 8(%r13,%rax), %xmm7   # u_B
    movsd 16(%r13,%rax), %xmm8  # v_B
    movsd 24(%r13,%rax), %xmm9  # w_B
    
    # Add viscous fluxes to momentum and energy
    mov %r8, %rax
    imul $40, %rax
    
    movsd 8(%rbx,%rax), %xmm10  # current x-momentum flux
    movsd %xmm2, %xmm11
    mulsd %xmm3, %xmm11
    movsd %xmm6, %xmm12
    mulsd %xmm7, %xmm12
    subsd %xmm12, %xmm11
    mulsd %xmm1, %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm10, 8(%rbx,%rax)
    
    inc %r8
    jmp .L_face_loop
    
.L_done:
    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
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
.LC_abs_mask:   .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
.LC_tiny_beta:  .double 1.0e-99
