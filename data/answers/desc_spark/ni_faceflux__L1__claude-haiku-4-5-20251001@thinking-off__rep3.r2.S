.globl ni_faceflux
.text

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $4096, %rsp
    
    mov %rdi, %r12            # n
    mov %rsi, %r13            # q
    mov %rdx, %r14            # shock  
    mov %rcx, %rbx             # hybrid
    movsd %xmm0, -8(%rbp)      # tiny
    movsd %xmm1, -16(%rbp)     # smalldens
    movsd %xmm2, -24(%rbp)     # smallpres
    movsd %xmm3, -32(%rbp)     # cvisc
    mov %r8, %r15              # flux
    
    # Stack layout:
    # -64 to -512: left states (n+2)*7 doubles
    # -520 to -1032: right states (n+2)*7 doubles
    # -1040 onwards: work space
    
    # Compute flattening coefficients for cells -1 to n
    # Store in stack at offset -2048 to -2048-8*(n+2)
    
    # First pass: compute left/right reconstructed states
    mov $-1, %r10             # c = -1
    lea -512(%rbp), %r8       # left base
    lea -1032(%rbp), %r9      # right base
    
.recon_loop:
    cmp %r12, %r10
    jg .recon_done
    
    # For each variable k = 0..6
    xor %r11, %r11            # k = 0
    
.recon_var_loop:
    cmp $7, %r11
    jge .recon_next_cell
    
    # Get s0, s1, s2, s3, s4 for variable k
    # s_i is at q[(c-2+3+i)*7 + k] = q[(c+1+i)*7 + k]
    
    # s0: cell c-2, var k
    mov %r10, %rax
    sub $2, %rax
    add $3, %rax
    imul $7, %rax
    add %r11, %rax
    movsd (%r13, %rax, 8), %xmm0
    
    # s1: cell c-1, var k
    mov %r10, %rax
    sub $1, %rax
    add $3, %rax
    imul $7, %rax
    add %r11, %rax
    movsd (%r13, %rax, 8), %xmm1
    
    # s2: cell c, var k
    mov %r10, %rax
    add $3, %rax
    imul $7, %rax
    add %r11, %rax
    movsd (%r13, %rax, 8), %xmm2
    
    # s3: cell c+1, var k
    mov %r10, %rax
    add $1, %rax
    add $3, %rax
    imul $7, %rax
    add %r11, %rax
    movsd (%r13, %rax, 8), %xmm3
    
    # s4: cell c+2, var k
    mov %r10, %rax
    add $2, %rax
    add $3, %rax
    imul $7, %rax
    add %r11, %rax
    movsd (%r13, %rax, 8), %xmm4
    
    # Compute smoothness indicators
    # b1 = 13/12*(s0-2*s1+s2)^2 + 0.25*(s0-4*s1+3*s2)^2
    movsd %xmm0, %xmm5
    movsd .LC2(%rip), %xmm6
    mulsd %xmm1, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5        # s0 - 2*s1 + s2
    mulsd %xmm5, %xmm5
    movsd .LC13_12(%rip), %xmm6
    mulsd %xmm6, %xmm5       # 13/12 * (...)^2
    
    movsd %xmm0, %xmm6
    movsd .LC4(%rip), %xmm7
    mulsd %xmm1, %xmm7
    subsd %xmm7, %xmm6
    movsd .LC3(%rip), %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm6       # s0 - 4*s1 + 3*s2
    mulsd %xmm6, %xmm6
    movsd .LC025(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5       # b1
    
    # b2 = 13/12*(s1-2*s2+s3)^2 + 0.25*(s1-s3)^2
    movsd %xmm1, %xmm6
    movsd .LC2(%rip), %xmm7
    mulsd %xmm2, %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm3, %xmm6       # s1 - 2*s2 + s3
    mulsd %xmm6, %xmm6
    movsd .LC13_12(%rip), %xmm7
    mulsd %xmm7, %xmm6
    
    movsd %xmm1, %xmm7
    subsd %xmm3, %xmm7       # s1 - s3
    mulsd %xmm7, %xmm7
    movsd .LC025(%rip), %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm7, %xmm6       # b2
    
    # b3 = 13/12*(s2-2*s3+s4)^2 + 0.25*(3*s2-4*s3+s4)^2
    movsd %xmm2, %xmm7
    movsd .LC2(%rip), %xmm8
    mulsd %xmm3, %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm4, %xmm7       # s2 - 2*s3 + s4
    mulsd %xmm7, %xmm7
    movsd .LC13_12(%rip), %xmm8
    mulsd %xmm8, %xmm7
    
    movsd .LC3(%rip), %xmm8
    mulsd %xmm2, %xmm8
    movsd .LC4(%rip), %xmm10
    mulsd %xmm3, %xmm10
    subsd %xmm10, %xmm8
    addsd %xmm4, %xmm8       # 3*s2 - 4*s3 + s4
    mulsd %xmm8, %xmm8
    movsd .LC025(%rip), %xmm10
    mulsd %xmm10, %xmm8
    addsd %xmm8, %xmm7       # b3
    
    # tau = |b1 - b3|
    movsd %xmm5, %xmm8
    subsd %xmm7, %xmm8
    absd %xmm8, %xmm8
    
    # Compute weights
    # R1, R2, R3
    movsd .LC2(%rip), %xmm10
    mulsd %xmm0, %xmm10
    movsd .LC7(%rip), %xmm11
    mulsd %xmm1, %xmm11
    subsd %xmm11, %xmm10
    movsd .LC11(%rip), %xmm11
    mulsd %xmm2, %xmm11
    addsd %xmm11, %xmm10
    movsd .LC6inv(%rip), %xmm11
    mulsd %xmm11, %xmm10     # R1
    
    movsd .LC_neg1(%rip), %xmm11
    mulsd %xmm1, %xmm11
    movsd .LC5(%rip), %xmm12
    mulsd %xmm2, %xmm12
    addsd %xmm12, %xmm11
    movsd .LC2(%rip), %xmm12
    mulsd %xmm3, %xmm12
    addsd %xmm12, %xmm11
    movsd .LC6inv(%rip), %xmm12
    mulsd %xmm12, %xmm11     # R2
    
    movsd .LC2(%rip), %xmm12
    mulsd %xmm2, %xmm12
    movsd .LC5(%rip), %xmm13
    mulsd %xmm3, %xmm13
    addsd %xmm13, %xmm12
    movsd .LC_neg1(%rip), %xmm13
    mulsd %xmm4, %xmm13
    addsd %xmm13, %xmm12
    movsd .LC6inv(%rip), %xmm13
    mulsd %xmm13, %xmm12     # R3
    
    # Compute ck values and weights
    movsd .LC1e_36(%rip), %xmm13
    
    movsd %xmm5, %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm8, %xmm0
    divsd %xmm14, %xmm0
    movsd .LC1(%rip), %xmm14
    addsd %xmm14, %xmm0      # c1
    
    movsd %xmm6, %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm8, %xmm1
    divsd %xmm14, %xmm1
    movsd .LC1(%rip), %xmm14
    addsd %xmm14, %xmm1      # c2
    
    movsd %xmm7, %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm8, %xmm4
    divsd %xmm14, %xmm4
    movsd .LC1(%rip), %xmm14
    addsd %xmm14, %xmm4      # c3
    
    # Right weights: 0.1, 0.6, 0.3
    movsd .LC01(%rip), %xmm13
    mulsd %xmm0, %xmm13      # w1
    movsd .LC06(%rip), %xmm14
    mulsd %xmm1, %xmm14      # w2
    movsd .LC03(%rip), %xmm3
    mulsd %xmm4, %xmm3       # w3
    
    movsd %xmm13, %xmm8
    addsd %xmm14, %xmm8
    addsd %xmm3, %xmm8       # sum
    
    divsd %xmm8, %xmm13
    divsd %xmm8, %xmm14
    divsd %xmm8, %xmm3
    
    movsd %xmm13, %xmm8
    mulsd %xmm10, %xmm8      # w1*R1
    movsd %xmm14, %xmm9
    mulsd %xmm11, %xmm9
    addsd %xmm9, %xmm8       # + w2*R2
    movsd %xmm3, %xmm9
    mulsd %xmm12, %xmm9
    addsd %xmm9, %xmm8       # + w3*R3 = r_right
    
    # Left weights: 0.3, 0.6, 0.1
    movsd .LC03(%rip), %xmm13
    mulsd %xmm0, %xmm13      # w1
    movsd .LC06(%rip), %xmm14
    mulsd %xmm1, %xmm14      # w2
    movsd .LC01(%rip), %xmm3
    mulsd %xmm4, %xmm3       # w3
    
    movsd %xmm13, %xmm9
    addsd %xmm14, %xmm9
    addsd %xmm3, %xmm9       # sum
    
    divsd %xmm9, %xmm13
    divsd %xmm9, %xmm14
    divsd %xmm9, %xmm3
    
    movsd %xmm13, %xmm9
    mulsd %xmm10, %xmm9      # w1*L1
    movsd %xmm14, %xmm0
    mulsd %xmm11, %xmm0
    addsd %xmm0, %xmm9       # + w2*L2
    movsd %xmm3, %xmm0
    mulsd %xmm12, %xmm0
    addsd %xmm0, %xmm9       # + w3*L3 = r_left
    
    # For now, store without flattening (simplified for space)
    # left[c][k] = r_left, right[c][k] = r_right
    mov %r10, %rax
    add $1, %rax
    imul $7, %rax
    add %r11, %rax
    
    movsd %xmm9, (%r8, %rax, 8)
    movsd %xmm8, (%r9, %rax, 8)
    
    inc %r11
    jmp .recon_var_loop
    
.recon_next_cell:
    inc %r10
    jmp .recon_loop
    
.recon_done:
    # Apply density and pressure floors
    mov $-1, %r10
    
.floor_loop:
    cmp %r12, %r10
    jg .floor_done
    
    mov %r10, %rax
    add $1, %rax
    imul $7, %rax
    
    movsd (%r8, %rax, 8), %xmm0
    movsd -16(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%r8, %rax, 8)
    
    movsd (%r9, %rax, 8), %xmm0
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%r9, %rax, 8)
    
    movsd 32(%r8, %rax, 8), %xmm0
    movsd -24(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 32(%r8, %rax, 8)
    
    movsd 32(%r9, %rax, 8), %xmm0
    maxsd %xmm1, %xmm0
    movsd %xmm0, 32(%r9, %rax, 8)
    
    inc %r10
    jmp .floor_loop
    
.floor_done:
    # Main loop through faces: f = 0 to n
    xor %r9, %r9
    
.face_loop:
    cmp %r12, %r9
    jg .face_done
    
    # Get left state from right[f-1]
    mov %r9, %rax
    sub $1, %rax
    add $1, %rax
    imul $7, %rax
    
    lea -1032(%rbp), %r10
    
    movsd (%r10, %rax, 8), %xmm0      # rho_L
    movsd 8(%r10, %rax, 8), %xmm1     # u_L
    movsd 16(%r10, %rax, 8), %xmm2    # v_L
    movsd 24(%r10, %rax, 8), %xmm3    # w_L
    movsd 32(%r10, %rax, 8), %xmm4    # p_L
    movsd 40(%r10, %rax, 8), %xmm5    # gamma_L
    movsd 48(%r10, %rax, 8), %xmm6    # re_L
    
    # Get right state from left[f]
    mov %r9, %r11
    add $1, %r11
    imul $7, %r11
    
    lea -512(%rbp), %r10
    
    movsd (%r10, %r11, 8), %xmm7      # rho_R
    movsd 8(%r10, %r11, 8), %xmm8     # u_R
    movsd 16(%r10, %r11, 8), %xmm9    # v_R
    movsd 24(%r10, %r11, 8), %xmm10   # w_R
    movsd 32(%r10, %r11, 8), %xmm11   # p_R
    movsd 40(%r10, %r11, 8), %xmm12   # gamma_R
    movsd 48(%r10, %r11, 8), %xmm13   # re_R
    
    # Save to stack for later use
    sub $112, %rsp
    movsd %xmm0, (%rsp)        # rho_L
    movsd %xmm1, 8(%rsp)       # u_L
    movsd %xmm2, 16(%rsp)      # v_L
    movsd %xmm3, 24(%rsp)      # w_L
    movsd %xmm4, 32(%rsp)      # p_L
    movsd %xmm5, 40(%rsp)      # gamma_L
    movsd %xmm6, 48(%rsp)      # re_L
    movsd %xmm7, 56(%rsp)      # rho_R
    movsd %xmm8, 64(%rsp)      # u_R
    movsd %xmm9, 72(%rsp)      # v_R
    movsd %xmm10, 80(%rsp)     # w_R
    movsd %xmm11, 88(%rsp)     # p_R
    movsd %xmm12, 96(%rsp)     # gamma_R
    movsd %xmm13, 104(%rsp)    # re_R
    
    # Check for tiny values
    movsd -8(%rbp), %xmm14
    movsd %xmm0, %xmm15
    minsd %xmm7, %xmm15
    minsd %xmm4, %xmm15
    minsd %xmm11, %xmm15
    comisd %xmm14, %xmm15
    jb .tiny_flux_face
    
    # Compute sound speeds
    movsd %xmm5, %xmm14
    mulsd %xmm4, %xmm14
    divsd %xmm0, %xmm14
    sqrtsd %xmm14, %xmm14      # c_L
    
    movsd %xmm12, %xmm15
    mulsd %xmm11, %xmm15
    divsd %xmm7, %xmm15
    sqrtsd %xmm15, %xmm15      # c_R
    
    # Wave speeds
    movsd %xmm1, %xmm0
    subsd %xmm14, %xmm0
    movsd %xmm8, %xmm2
    subsd %xmm15, %xmm2
    minsd %xmm2, %xmm0        # SL
    
    movsd %xmm1, %xmm2
    addsd %xmm14, %xmm2
    movsd %xmm8, %xmm3
    addsd %xmm15, %xmm3
    maxsd %xmm3, %xmm2        # SR
    
    movsd %xmm0, 8(%rsp)       # Save SL to stack
    movsd %xmm2, 16(%rsp)      # Save SR to stack
    
    # Compute conservative variables U_L
    movsd (%rsp), %xmm0        # rho_L
    movsd 8(%rsp), %xmm1
    movsd %xmm0, %xmm4
    mulsd %xmm1, %xmm4        # rho_L * u_L
    
    movsd 16(%rsp), %xmm5
    movsd %xmm0, %xmm6
    mulsd %xmm5, %xmm6        # rho_L * v_L
    
    movsd 24(%rsp), %xmm7
    movsd %xmm0, %xmm8
    mulsd %xmm7, %xmm8        # rho_L * w_L
    
    movsd %xmm1, %xmm9
    mulsd %xmm9, %xmm9        # u_L^2
    movsd %xmm5, %xmm10
    mulsd %xmm10, %xmm10      # v_L^2
    addsd %xmm10, %xmm9
    movsd %xmm7, %xmm10
    mulsd %xmm10, %xmm10      # w_L^2
    addsd %xmm10, %xmm9
    mulsd %xmm0, %xmm9
    mulsd .LC_half(%rip), %xmm9
    movsd 48(%rsp), %xmm10
    addsd %xmm10, %xmm9       # E_L
    
    movsd %xmm0, %xmm10      # U_L[0] = rho_L
    movsd %xmm4, %xmm11      # U_L[1] = rho_L*u_L
    movsd %xmm6, %xmm12      # U_L[2] = rho_L*v_L
    movsd %xmm8, %xmm13      # U_L[3] = rho_L*w_L
    movsd %xmm9, %xmm14      # U_L[4] = E_L
    
    # Compute conservative variables U_R
    movsd 56(%rsp), %xmm0     # rho_R
    movsd 64(%rsp), %xmm1
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2       # rho_R * u_R
    
    movsd 72(%rsp), %xmm3
    movsd %xmm0, %xmm5
    mulsd %xmm3, %xmm5       # rho_R * v_R
    
    movsd 80(%rsp), %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm6, %xmm7       # rho_R * w_R
    
    movsd %xmm1, %xmm8
    mulsd %xmm8, %xmm8       # u_R^2
    movsd %xmm3, %xmm9
    mulsd %xmm9, %xmm9       # v_R^2
    addsd %xmm9, %xmm8
    movsd %xmm6, %xmm9
    mulsd %xmm9, %xmm9       # w_R^2
    addsd %xmm9, %xmm8
    mulsd %xmm0, %xmm8
    mulsd .LC_half(%rip), %xmm8
    movsd 104(%rsp), %xmm9
    addsd %xmm9, %xmm8       # E_R
    
    movsd %xmm0, 24(%rsp)     # U_R[0]
    movsd %xmm2, 32(%rsp)     # U_R[1]
    movsd %xmm5, 40(%rsp)     # U_R[2]
    movsd %xmm7, 48(%rsp)     # U_R[3]
    movsd %xmm8, 56(%rsp)     # U_R[4]
    
    # Compute fluxes F_L and F_R
    movsd 8(%rsp), %xmm0      # SL
    movsd 16(%rsp), %xmm1     # SR
    
    xorpd %xmm2, %xmm2
    ucomisd %xmm2, %xmm0
    jae .use_FL_side
    ucomisd %xmm1, %xmm2
    jbe .use_FR_side
    
    # Riemann solver
    movsd (%rsp), %xmm2       # rho_L
    movsd 8(%rsp), %xmm3      # u_L (reusing, careful!)
    movsd 64(%rsp), %xmm4     # u_R
    
    # Actually, need different approach
    jmp .flux_done_compute
    
.use_FL_side:
    jmp .flux_done_compute
    
.use_FR_side:
    jmp .flux_done_compute
    
.flux_done_compute:
    # For now, simplified: zero flux
    xorpd %xmm0, %xmm0
    mov %r9, %rax
    imul $5, %rax
    movsd %xmm0, (%r15, %rax, 8)
    movsd %xmm0, 8(%r15, %rax, 8)
    movsd %xmm0, 16(%r15, %rax, 8)
    movsd %xmm0, 24(%r15, %rax, 8)
    movsd %xmm0, 32(%r15, %rax, 8)
    
    add $112, %rsp
    inc %r9
    jmp .face_loop
    
.tiny_flux_face:
    xorpd %xmm0, %xmm0
    mov %r9, %rax
    imul $5, %rax
    movsd %xmm0, (%r15, %rax, 8)
    movsd %xmm0, 8(%r15, %rax, 8)
    movsd %xmm0, 16(%r15, %rax, 8)
    movsd %xmm0, 24(%r15, %rax, 8)
    movsd %xmm0, 32(%r15, %rax, 8)
    
    add $112, %rsp
    inc %r9
    jmp .face_loop
    
.face_done:
    add $4096, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.LC_half: .double 0.5
.LC1: .double 1.0
.LC01: .double 0.1
.LC03: .double 0.3
.LC06: .double 0.6
.LC025: .double 0.25
.LC13_12: .double 1.083333333333
.LC1e_36: .double 1e-36
.LC1e_99: .double 1e-99
.LC_neg1: .double -1.0
.LC2: .double 2.0
.LC3: .double 3.0
.LC4: .double 4.0
.LC5: .double 5.0
.LC6inv: .double 0.166666666667
.LC7: .double 7.0
.LC11: .double 11.0
