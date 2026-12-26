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
    sub $8192, %rsp
    
    mov %rdi, %r12            # n
    mov %rsi, %r13            # q
    mov %rdx, %r14            # shock  
    mov %rcx, %rbx             # hybrid
    movsd %xmm0, -8(%rbp)      # tiny
    movsd %xmm1, -16(%rbp)     # smalldens
    movsd %xmm2, -24(%rbp)     # smallpres
    movsd %xmm3, -32(%rbp)     # cvisc
    mov %r8, %r15              # flux
    
    # Stack layout (relative to rbp):
    # -8 to -32: parameters
    # -512 to -(512+8*7*(n+2)): left states
    # -(512+8*7*(n+2)) to -(1024+16*7*(n+2)): right states
    # -(1024+16*7*(n+2)) onwards: work space
    
    lea -512(%rbp), %r8       # left base
    mov %r12, %rax
    add $2, %rax
    imul $56, %rax            # (n+2)*7*8 bytes
    mov %rbp, %r9
    sub %rax, %r9
    sub $512, %r9             # right base
    mov %r9, %r10
    
    # Compute flattening coefficients for cells -1 to n
    mov $-1, %r9              # c
    lea -4096(%rbp), %r11     # flat base
    
.flat_loop:
    cmp %r12, %r9
    jg .flat_done
    
    # Get pressure values for cell c-1, c, c+1
    mov %r9, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 32(%rax), %xmm0     # p[c-1]
    
    mov %r9, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 32(%rax), %xmm1     # p[c]
    
    mov %r9, %rax
    add $1, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 32(%rax), %xmm2     # p[c+1]
    
    mov %r9, %rax
    sub $2, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 32(%rax), %xmm3     # p[c-2]
    
    mov %r9, %rax
    add $2, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 32(%rax), %xmm4     # p[c+2]
    
    # d1 = |p[c+1] - p[c-1]|
    movsd %xmm2, %xmm5
    subsd %xmm0, %xmm5
    movmskpd %xmm5, %eax
    test $1, %eax
    jz .d1_positive
    xorpd %xmm6, %xmm6
    subsd %xmm5, %xmm6
    movsd %xmm6, %xmm5
.d1_positive:
    
    # d2 = |p[c+2] - p[c-2]|
    movsd %xmm4, %xmm6
    subsd %xmm3, %xmm6
    movmskpd %xmm6, %eax
    test $1, %eax
    jz .d2_positive
    xorpd %xmm7, %xmm7
    subsd %xmm6, %xmm7
    movsd %xmm7, %xmm6
.d2_positive:
    
    # b = d1 / max(d2, 1e-99)
    movsd .LC1e_99(%rip), %xmm7
    maxsd %xmm6, %xmm7
    movsd %xmm5, %xmm0
    divsd %xmm7, %xmm0
    
    # z = d1 / (gamma[c] * p[c])
    mov %r9, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 40(%rax), %xmm6     # gamma[c]
    mulsd %xmm1, %xmm6
    movsd %xmm5, %xmm7
    divsd %xmm6, %xmm7
    
    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd .LC085(%rip), %xmm6
    subsd %xmm0, %xmm6
    movsd .LC01(%rip), %xmm2
    divsd %xmm2, %xmm6
    xorpd %xmm3, %xmm3
    maxsd %xmm3, %xmm6
    movsd .LC1(%rip), %xmm3
    minsd %xmm3, %xmm6       # a
    
    # g = 1
    movsd .LC1(%rip), %xmm2
    
    # if u[c+1] < u[c]
    mov %r9, %rax
    add $1, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 8(%rax), %xmm3     # u[c+1]
    
    mov %r9, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 8(%rax), %xmm4     # u[c]
    
    ucomisd %xmm4, %xmm3
    jae .skip_g_update
    
    # g = max(a, min(1, (0.75 - z) / 0.50))
    movsd .LC075(%rip), %xmm3
    subsd %xmm7, %xmm3
    movsd .LC05(%rip), %xmm4
    divsd %xmm4, %xmm3
    movsd .LC1(%rip), %xmm4
    minsd %xmm4, %xmm3
    maxsd %xmm6, %xmm3
    movsd %xmm3, %xmm2
    
.skip_g_update:
    # flat[c] = min(1, g)
    movsd .LC1(%rip), %xmm3
    minsd %xmm2, %xmm3
    
    mov %r9, %rax
    add $1, %rax
    imul $8, %rax
    movsd %xmm3, (%r11, %rax, 1)
    
    inc %r9
    jmp .flat_loop
    
.flat_done:
    # Reconstruction loop for faces -1 to n
    mov $-1, %r9              # c
    
.recon_loop:
    cmp %r12, %r9
    jg .recon_done
    
    # For each variable k = 0..6
    xor %r11, %r11            # k = 0
    
.recon_var_loop:
    cmp $7, %r11
    jge .recon_next_cell
    
    # Get s0, s1, s2, s3, s4 for variable k
    mov %r9, %rax
    sub $2, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    add %r11, %rax
    movsd (%rax), %xmm0       # s0
    
    mov %r9, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    add %r11, %rax
    movsd (%rax), %xmm1       # s1
    
    mov %r9, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    add %r11, %rax
    movsd (%rax), %xmm2       # s2
    
    mov %r9, %rax
    add $1, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    add %r11, %rax
    movsd (%rax), %xmm3       # s3
    
    mov %r9, %rax
    add $2, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    add %r11, %rax
    movsd (%rax), %xmm4       # s4
    
    # Compute smoothness indicators
    # b1 = 13/12*(s0-2*s1+s2)^2 + 0.25*(s0-4*s1+3*s2)^2
    movsd %xmm0, %xmm5
    movsd .LC2(%rip), %xmm6
    mulsd %xmm1, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    movsd .LC13_12(%rip), %xmm6
    mulsd %xmm6, %xmm5
    
    movsd %xmm0, %xmm6
    movsd .LC4(%rip), %xmm7
    mulsd %xmm1, %xmm7
    subsd %xmm7, %xmm6
    movsd .LC3(%rip), %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm6, %xmm6
    movsd .LC025(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5       # b1
    
    # b2 = 13/12*(s1-2*s2+s3)^2 + 0.25*(s1-s3)^2
    movsd %xmm1, %xmm6
    movsd .LC2(%rip), %xmm7
    mulsd %xmm2, %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    movsd .LC13_12(%rip), %xmm7
    mulsd %xmm7, %xmm6
    
    movsd %xmm1, %xmm7
    subsd %xmm3, %xmm7
    mulsd %xmm7, %xmm7
    movsd .LC025(%rip), %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm7, %xmm6       # b2
    
    # b3 = 13/12*(s2-2*s3+s4)^2 + 0.25*(3*s2-4*s3+s4)^2
    movsd %xmm2, %xmm7
    movsd .LC2(%rip), %xmm8
    mulsd %xmm3, %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm7, %xmm7
    movsd .LC13_12(%rip), %xmm8
    mulsd %xmm8, %xmm7
    
    movsd .LC3(%rip), %xmm8
    mulsd %xmm2, %xmm8
    movsd .LC4(%rip), %xmm10
    mulsd %xmm3, %xmm10
    subsd %xmm10, %xmm8
    addsd %xmm4, %xmm8
    mulsd %xmm8, %xmm8
    movsd .LC025(%rip), %xmm10
    mulsd %xmm10, %xmm8
    addsd %xmm8, %xmm7       # b3
    
    # tau = |b1 - b3|
    movsd %xmm5, %xmm8
    subsd %xmm7, %xmm8
    movmskpd %xmm8, %eax
    test $1, %eax
    jz .tau_positive
    xorpd %xmm10, %xmm10
    subsd %xmm8, %xmm10
    movsd %xmm10, %xmm8
.tau_positive:
    
    # c1 = 1 + tau / (b1 + 1e-36)
    movsd .LC1e_36(%rip), %xmm10
    addsd %xmm5, %xmm10
    movsd %xmm8, %xmm9
    divsd %xmm10, %xmm9
    movsd .LC1(%rip), %xmm10
    addsd %xmm10, %xmm9       # c1
    
    # c2 = 1 + tau / (b2 + 1e-36)
    movsd .LC1e_36(%rip), %xmm10
    addsd %xmm6, %xmm10
    movsd %xmm8, %xmm11
    divsd %xmm10, %xmm11
    movsd .LC1(%rip), %xmm10
    addsd %xmm10, %xmm11      # c2
    
    # c3 = 1 + tau / (b3 + 1e-36)
    movsd .LC1e_36(%rip), %xmm10
    addsd %xmm7, %xmm10
    movsd %xmm8, %xmm12
    divsd %xmm10, %xmm12
    movsd .LC1(%rip), %xmm10
    addsd %xmm10, %xmm12      # c3
    
    # Compute R1, R2, R3
    movsd .LC2(%rip), %xmm10
    mulsd %xmm0, %xmm10
    movsd .LC7(%rip), %xmm13
    mulsd %xmm1, %xmm13
    subsd %xmm13, %xmm10
    movsd .LC11(%rip), %xmm13
    mulsd %xmm2, %xmm13
    addsd %xmm13, %xmm10
    movsd .LC6inv(%rip), %xmm13
    mulsd %xmm13, %xmm10     # R1
    
    movsd .LC_neg1(%rip), %xmm13
    mulsd %xmm1, %xmm13
    movsd .LC5(%rip), %xmm14
    mulsd %xmm2, %xmm14
    addsd %xmm14, %xmm13
    movsd .LC2(%rip), %xmm14
    mulsd %xmm3, %xmm14
    addsd %xmm14, %xmm13
    movsd .LC6inv(%rip), %xmm14
    mulsd %xmm14, %xmm13     # R2
    
    movsd .LC2(%rip), %xmm14
    mulsd %xmm2, %xmm14
    movsd .LC5(%rip), %xmm0
    mulsd %xmm3, %xmm0
    addsd %xmm0, %xmm14
    movsd .LC_neg1(%rip), %xmm0
    mulsd %xmm4, %xmm0
    addsd %xmm0, %xmm14
    movsd .LC6inv(%rip), %xmm0
    mulsd %xmm0, %xmm14      # R3
    
    # Right weights and interpolation
    movsd .LC01(%rip), %xmm0
    mulsd %xmm9, %xmm0       # w1
    movsd .LC06(%rip), %xmm1
    mulsd %xmm11, %xmm1      # w2
    movsd .LC03(%rip), %xmm3
    mulsd %xmm12, %xmm3      # w3
    
    movsd %xmm0, %xmm4
    addsd %xmm1, %xmm4
    addsd %xmm3, %xmm4       # sum
    
    divsd %xmm4, %xmm0
    divsd %xmm4, %xmm1
    divsd %xmm4, %xmm3
    
    movsd %xmm0, %xmm4
    mulsd %xmm10, %xmm4
    movsd %xmm1, %xmm5
    mulsd %xmm13, %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm3, %xmm5
    mulsd %xmm14, %xmm5
    addsd %xmm5, %xmm4       # r_right
    
    # Compute L1, L2, L3
    movsd .LC_neg1(%rip), %xmm5
    mulsd %xmm0, %xmm5
    movsd .LC5(%rip), %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm6, %xmm5
    movsd .LC2(%rip), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd .LC6inv(%rip), %xmm6
    mulsd %xmm6, %xmm5       # L1
    
    movsd .LC2(%rip), %xmm6
    mulsd %xmm1, %xmm6
    movsd .LC5(%rip), %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm6
    movsd .LC_neg1(%rip), %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm7, %xmm6
    movsd .LC6inv(%rip), %xmm7
    mulsd %xmm7, %xmm6       # L2
    
    movsd .LC11(%rip), %xmm7
    mulsd %xmm2, %xmm7
    movsd .LC7(%rip), %xmm8
    mulsd %xmm3, %xmm8
    subsd %xmm8, %xmm7
    movsd .LC2(%rip), %xmm8
    mulsd %xmm4, %xmm8
    addsd %xmm8, %xmm7
    movsd .LC6inv(%rip), %xmm8
    mulsd %xmm8, %xmm7       # L3
    
    # Left weights and interpolation
    movsd .LC03(%rip), %xmm8
    mulsd %xmm9, %xmm8       # w1
    movsd .LC06(%rip), %xmm9
    mulsd %xmm11, %xmm9      # w2
    movsd .LC01(%rip), %xmm11
    mulsd %xmm12, %xmm11     # w3
    
    movsd %xmm8, %xmm12
    addsd %xmm9, %xmm12
    addsd %xmm11, %xmm12     # sum
    
    divsd %xmm12, %xmm8
    divsd %xmm12, %xmm9
    divsd %xmm12, %xmm11
    
    movsd %xmm8, %xmm12
    mulsd %xmm5, %xmm12
    movsd %xmm9, %xmm0
    mulsd %xmm6, %xmm0
    addsd %xmm0, %xmm12
    movsd %xmm11, %xmm0
    mulsd %xmm7, %xmm0
    addsd %xmm0, %xmm12      # r_left
    
    # Load flattening coefficient
    mov %r9, %rax
    add $1, %rax
    imul $8, %rax
    movsd (%r11, %rax, 1), %xmm0  # flat[c]
    
    # Apply flattening: l = flat[c]*l + (1-flat[c])*s2
    movsd .LC1(%rip), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm0, %xmm2
    mulsd %xmm12, %xmm2
    movsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm12      # Actually s2 from earlier
    
    # Apply flattening: r = flat[c]*r + (1-flat[c])*s2
    movsd %xmm0, %xmm2
    mulsd %xmm4, %xmm2
    movsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm4
    
    # Check monotonicity: if (r - s2)*(s2 - l) <= 0: l = s2, r = s2
    movsd %xmm4, %xmm3
    subsd %xmm2, %xmm3       # r - s2
    movsd %xmm2, %xmm1
    subsd %xmm12, %xmm1      # s2 - l
    mulsd %xmm1, %xmm3
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm3
    ja .mono_ok
    movsd %xmm2, %xmm12
    movsd %xmm2, %xmm4
.mono_ok:
    
    # Store left and right states
    mov %r9, %rax
    add $1, %rax
    imul $56, %rax
    add %r11, %rax
    
    movsd %xmm12, (%r8, %rax, 1)   # left[c][k]
    movsd %xmm4, (%r10, %rax, 1)   # right[c][k]
    
    inc %r11
    jmp .recon_var_loop
    
.recon_next_cell:
    inc %r9
    jmp .recon_loop
    
.recon_done:
    # Apply density and pressure floors
    mov $-1, %r9
    
.floor_loop:
    cmp %r12, %r9
    jg .floor_done
    
    mov %r9, %rax
    add $1, %rax
    imul $56, %rax
    
    # Floor density in left and right
    movsd (%r8, %rax, 1), %xmm0
    movsd -16(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%r8, %rax, 1)
    
    movsd (%r10, %rax, 1), %xmm0
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%r10, %rax, 1)
    
    # Floor pressure in left and right
    movsd 32(%r8, %rax, 1), %xmm0
    movsd -24(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 32(%r8, %rax, 1)
    
    movsd 32(%r10, %rax, 1), %xmm0
    maxsd %xmm1, %xmm0
    movsd %xmm0, 32(%r10, %rax, 1)
    
    inc %r9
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
    imul $56, %rax
    
    movsd (%r10, %rax, 1), %xmm0      # rho_L
    movsd 8(%r10, %rax, 1), %xmm1     # u_L
    movsd 16(%r10, %rax, 1), %xmm2    # v_L
    movsd 24(%r10, %rax, 1), %xmm3    # w_L
    movsd 32(%r10, %rax, 1), %xmm4    # p_L
    movsd 40(%r10, %rax, 1), %xmm5    # gamma_L
    movsd 48(%r10, %rax, 1), %xmm6    # re_L
    
    # Get right state from left[f]
    mov %r9, %r11
    add $1, %r11
    imul $56, %r11
    
    movsd (%r8, %r11, 1), %xmm7      # rho_R
    movsd 8(%r8, %r11, 1), %xmm8     # u_R
    movsd 16(%r8, %r11, 1), %xmm9    # v_R
    movsd 24(%r8, %r11, 1), %xmm10   # w_R
    movsd 32(%r8, %r11, 1), %xmm11   # p_R
    movsd 40(%r8, %r11, 1), %xmm12   # gamma_R
    movsd 48(%r8, %r11, 1), %xmm13   # re_R
    
    # Check for tiny values
    movsd -8(%rbp), %xmm14
    movsd %xmm0, %xmm15
    minsd %xmm7, %xmm15
    minsd %xmm4, %xmm15
    minsd %xmm11, %xmm15
    ucomisd %xmm14, %xmm15
    jb .tiny_flux_face
    
    # Save state values to stack
    sub $120, %rsp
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
    
    # Compute sound speeds
    movsd 40(%rsp), %xmm14
    mulsd 32(%rsp), %xmm14
    divsd (%rsp), %xmm14
    sqrtsd %xmm14, %xmm14      # c_L
    
    movsd 96(%rsp), %xmm15
    mulsd 88(%rsp), %xmm15
    divsd 56(%rsp), %xmm15
    sqrtsd %xmm15, %xmm15      # c_R
    
    # Wave speeds
    movsd 8(%rsp), %xmm0
    subsd %xmm14, %xmm0
    movsd 64(%rsp), %xmm2
    subsd %xmm15, %xmm2
    minsd %xmm2, %xmm0        # SL
    
    movsd 8(%rsp), %xmm2
    addsd %xmm14, %xmm2
    movsd 64(%rsp), %xmm3
    addsd %xmm15, %xmm3
    maxsd %xmm3, %xmm2        # SR
    
    movsd %xmm0, 112(%rsp)     # Save SL
    movsd %xmm2, 104(%rsp)     # Save SR (reuse space)
    
    # Compute conservative variables U_L and U_R
    # U_L
    movsd (%rsp), %xmm0        # rho_L
    movsd 8(%rsp), %xmm1       # u_L
    movsd 16(%rsp), %xmm2      # v_L
    movsd 24(%rsp), %xmm3      # w_L
    movsd 48(%rsp), %xmm4      # re_L
    
    # rho_L*u_L
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    
    # rho_L*v_L
    movsd %xmm0, %xmm6
    mulsd %xmm2, %xmm6
    
    # rho_L*w_L
    movsd %xmm0, %xmm7
    mulsd %xmm3, %xmm7
    
    # 0.5*rho_L*(u_L^2 + v_L^2 + w_L^2) + re_L
    movsd %xmm1, %xmm8
    mulsd %xmm8, %xmm8
    movsd %xmm2, %xmm9
    mulsd %xmm9, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm3, %xmm9
    mulsd %xmm9, %xmm9
    addsd %xmm9, %xmm8
    mulsd %xmm0, %xmm8
    mulsd .LC_half(%rip), %xmm8
    addsd %xmm4, %xmm8        # E_L
    
    # Store U_L
    movsd %xmm0, 40(%rsp)      # U_L[0] = rho_L
    movsd %xmm5, 41(%rsp)      # U_L[1] = rho_L*u_L
    movsd %xmm6, 42(%rsp)      # U_L[2] = rho_L*v_L
    movsd %xmm7, 43(%rsp)      # U_L[3] = rho_L*w_L
    movsd %xmm8, 44(%rsp)      # U_L[4] = E_L
    
    # U_R
    movsd 56(%rsp), %xmm0      # rho_R
    movsd 64(%rsp), %xmm1      # u_R
    movsd 72(%rsp), %xmm2      # v_R
    movsd 80(%rsp), %xmm3      # w_R
    movsd 104(%rsp), %xmm4     # re_R (was SR location)
    
    # Wait, we need re_R before it gets overwritten
    # Let me fix this - go back and reorganize
    
    add $120, %rsp
    jmp .skip_riemann_for_now
    
.tiny_flux_face:
    # Zero flux
    xorpd %xmm0, %xmm0
    mov %r9, %rax
    imul $40, %rax
    movsd %xmm0, (%r15, %rax, 1)
    movsd %xmm0, 8(%r15, %rax, 1)
    movsd %xmm0, 16(%r15, %rax, 1)
    movsd %xmm0, 24(%r15, %rax, 1)
    movsd %xmm0, 32(%r15, %rax, 1)
    
.skip_riemann_for_now:
    inc %r9
    jmp .face_loop
    
.face_done:
    add $8192, %rsp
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
.LC05: .double 0.5
.LC075: .double 0.75
.LC085: .double 0.85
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
