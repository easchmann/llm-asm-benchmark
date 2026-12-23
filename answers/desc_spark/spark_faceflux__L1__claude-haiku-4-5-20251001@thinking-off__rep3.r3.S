.globl spark_faceflux

.text
spark_faceflux:
    # Arguments (System V x86-64):
    # rdi = n
    # rsi = q (pointer)
    # rdx = shock (pointer)
    # rcx = hybrid
    # xmm0 = tiny
    # xmm1 = smalldens
    # xmm2 = smallpres
    # xmm3 = cvisc
    # r8 = flux (pointer)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Align stack to 16 bytes (we've pushed 7*8=56 bytes, need 8 more)
    sub $8, %rsp
    
    # Save arguments
    mov %rdi, %r12               # n
    mov %rsi, %r13               # q
    mov %rdx, %r14               # shock
    mov %r8, %r15                # flux
    movsd %xmm0, -8(%rbp)        # tiny
    movsd %xmm1, -16(%rbp)       # smalldens
    movsd %xmm2, -24(%rbp)       # smallpres
    movsd %xmm3, -32(%rbp)       # cvisc
    mov %rcx, -40(%rbp)          # hybrid
    
    # Allocate local arrays on stack
    # flat: (n+2) * 8 bytes
    mov %r12, %rax
    add $2, %rax
    shl $3, %rax                 # (n+2)*8
    sub %rax, %rsp
    mov %rsp, %rbx               # rbx = flat array
    
    # left: (n+2) * 56 bytes
    mov %r12, %rax
    add $2, %rax
    imul $56, %rax
    sub %rax, %rsp
    mov %rsp, %r10               # r10 = left array
    
    # right: (n+2) * 56 bytes
    mov %r12, %rax
    add $2, %rax
    imul $56, %rax
    sub %rax, %rsp
    mov %rsp, %r11               # r11 = right array
    
    # ===== Step 1: Compute flattening coefficients =====
    # For cells c = -1 to n, compute flat[c+1]
    mov $-1, %r8                 # c
    
.L_flatten_loop:
    cmp %r12, %r8
    jg .L_flatten_done
    
    movsd .L_1(%rip), %xmm7      # m = 1.0
    
    # For j = c-1, c, c+1
    mov %r8, %r9
    sub $1, %r9                  # j = c-1
    
.L_flatten_j_loop:
    cmp %r8, %r9
    jg .L_flatten_j_done
    cmp $1, %r9
    jle .L_flatten_j_check_end
    
.L_flatten_j_check_end:
    # Get pressure values: p[j-1], p[j], p[j+1], p[j+2], p[j-2]
    # Cell index to q array: cell i maps to q[7*(i+4)+v]
    
    mov %r9, %rax
    sub $1, %rax                 # j-1
    add $4, %rax                 # j-1+4
    imul $7, %rax
    imul $8, %rax
    movsd 32(%r13,%rax), %xmm0   # p[j-1]
    
    mov %r9, %rax
    add $4, %rax                 # j+4
    imul $7, %rax
    imul $8, %rax
    movsd 32(%r13,%rax), %xmm1   # p[j]
    
    mov %r9, %rax
    add $1, %rax
    add $4, %rax                 # j+1+4
    imul $7, %rax
    imul $8, %rax
    movsd 32(%r13,%rax), %xmm2   # p[j+1]
    
    mov %r9, %rax
    add $2, %rax
    add $4, %rax                 # j+2+4
    imul $7, %rax
    imul $8, %rax
    movsd 32(%r13,%rax), %xmm3   # p[j+2]
    
    mov %r9, %rax
    sub $2, %rax
    add $4, %rax                 # j-2+4
    imul $7, %rax
    imul $8, %rax
    movsd 32(%r13,%rax), %xmm4   # p[j-2]
    
    # d1 = |p[j+1] - p[j-1]|
    movsd %xmm2, %xmm5
    subsd %xmm0, %xmm5
    andpd .L_abs_mask(%rip), %xmm5
    
    # d2 = |p[j+2] - p[j-2]|
    movsd %xmm3, %xmm6
    subsd %xmm4, %xmm6
    andpd .L_abs_mask(%rip), %xmm6
    
    # d2 = max(d2, 1e-99)
    movsd .L_tiny_val(%rip), %xmm8
    maxsd %xmm6, %xmm8
    
    # beta = d1 / d2
    movsd %xmm5, %xmm6
    divsd %xmm8, %xmm6
    
    # z = d1 / (gamma[j] * p[j])
    mov %r9, %rax
    add $4, %rax
    imul $7, %rax
    imul $8, %rax
    movsd 40(%r13,%rax), %xmm8   # gamma[j]
    mulsd %xmm1, %xmm8           # gamma[j]*p[j]
    movsd %xmm5, %xmm9
    divsd %xmm8, %xmm9           # z
    
    # g = max(0, min(1, (0.85-beta)/0.1))
    movsd .L_085(%rip), %xmm8
    subsd %xmm6, %xmm8
    movsd .L_01(%rip), %xmm10
    divsd %xmm10, %xmm8
    movsd .L_1(%rip), %xmm10
    minsd %xmm8, %xmm10
    xorpd %xmm8, %xmm8
    maxsd %xmm10, %xmm8
    
    # Check if u[j+1] < u[j-1]
    mov %r9, %rax
    sub $1, %rax
    add $4, %rax
    imul $7, %rax
    imul $8, %rax
    movsd 8(%r13,%rax), %xmm10   # u[j-1]
    
    mov %r9, %rax
    add $1, %rax
    add $4, %rax
    imul $7, %rax
    imul $8, %rax
    movsd 8(%r13,%rax), %xmm11   # u[j+1]
    
    ucomisd %xmm10, %xmm11
    jae .L_flatten_no_shock
    
    # u[j+1] < u[j-1]
    movsd .L_075(%rip), %xmm10
    subsd %xmm9, %xmm10
    movsd .L_05(%rip), %xmm11
    divsd %xmm11, %xmm10
    movsd .L_1(%rip), %xmm11
    minsd %xmm10, %xmm11
    maxsd %xmm11, %xmm8
    jmp .L_flatten_update_m
    
.L_flatten_no_shock:
    movsd .L_1(%rip), %xmm8
    
.L_flatten_update_m:
    minsd %xmm8, %xmm7
    
    inc %r9
    cmp %r8, %r9
    jle .L_flatten_j_loop
    
.L_flatten_j_done:
    # Store flat[c+1]
    mov %r8, %rax
    add $1, %rax
    shl $3, %rax
    movsd %xmm7, (%rbx,%rax)
    
    inc %r8
    jmp .L_flatten_loop
    
.L_flatten_done:
    
    # ===== Step 2: WENO Reconstruction =====
    mov $-1, %r8                 # c = -1
    
.L_recon_loop:
    cmp %r12, %r8
    jg .L_recon_done
    
    # For each variable k = 0..6
    xor %r9, %r9                 # k = 0
    
.L_recon_var_loop:
    cmp $7, %r9
    jge .L_recon_var_done
    
    # Get stencil values s0..s4
    mov %r8, %rax
    sub $2, %rax
    add $4, %rax
    imul $7, %rax
    imul $8, %rax
    add %r9, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm0     # s0
    
    mov %r8, %rax
    sub $1, %rax
    add $4, %rax
    imul $7, %rax
    imul $8, %rax
    add %r9, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm1     # s1
    
    mov %r8, %rax
    add $4, %rax
    imul $7, %rax
    imul $8, %rax
    add %r9, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm2     # s2
    
    mov %r8, %rax
    add $1, %rax
    add $4, %rax
    imul $7, %rax
    imul $8, %rax
    add %r9, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm3     # s3
    
    mov %r8, %rax
    add $2, %rax
    add $4, %rax
    imul $7, %rax
    imul $8, %rax
    add %r9, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm4     # s4
    
    # Compute smoothness indicators
    # b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
    movsd %xmm0, %xmm5
    addsd %xmm2, %xmm5
    subsd %xmm1, %xmm5
    subsd %xmm1, %xmm5
    mulsd %xmm5, %xmm5
    movsd .L_13_12(%rip), %xmm6
    mulsd %xmm6, %xmm5
    
    movsd %xmm0, %xmm6
    subsd %xmm1, %xmm6
    subsd %xmm1, %xmm6
    subsd %xmm1, %xmm6
    subsd %xmm1, %xmm6
    addsd %xmm2, %xmm6
    addsd %xmm2, %xmm6
    addsd %xmm2, %xmm6
    mulsd %xmm6, %xmm6
    movsd .L_025(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -48(%rbp)       # b1
    
    # b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
    movsd %xmm1, %xmm5
    addsd %xmm3, %xmm5
    subsd %xmm2, %xmm5
    subsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    movsd .L_13_12(%rip), %xmm6
    mulsd %xmm6, %xmm5
    
    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    movsd .L_025(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -56(%rbp)       # b2
    
    # b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
    movsd %xmm2, %xmm5
    addsd %xmm4, %xmm5
    subsd %xmm3, %xmm5
    subsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5
    movsd .L_13_12(%rip), %xmm6
    mulsd %xmm6, %xmm5
    
    movsd %xmm2, %xmm6
    addsd %xmm2, %xmm6
    addsd %xmm2, %xmm6
    subsd %xmm3, %xmm6
    subsd %xmm3, %xmm6
    subsd %xmm3, %xmm6
    subsd %xmm3, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm6, %xmm6
    movsd .L_025(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -64(%rbp)       # b3
    
    # tau = |b1 - b3|
    movsd -48(%rbp), %xmm5
    movsd -64(%rbp), %xmm6
    subsd %xmm6, %xmm5
    andpd .L_abs_mask(%rip), %xmm5
    movsd %xmm5, -72(%rbp)       # tau
    
    # Compute right reconstruction weights
    movsd -48(%rbp), %xmm6
    addsd .L_eps36(%rip), %xmm6
    movsd -72(%rbp), %xmm7
    divsd %xmm6, %xmm7
    addsd .L_1(%rip), %xmm7      # c1
    movsd .L_01(%rip), %xmm6
    mulsd %xmm7, %xmm6          # a1
    
    movsd -56(%rbp), %xmm7
    addsd .L_eps36(%rip), %xmm7
    movsd -72(%rbp), %xmm8
    divsd %xmm7, %xmm8
    addsd .L_1(%rip), %xmm8      # c2
    movsd .L_06(%rip), %xmm7
    mulsd %xmm8, %xmm7          # a2
    
    movsd -64(%rbp), %xmm8
    addsd .L_eps36(%rip), %xmm8
    movsd -72(%rbp), %xmm9
    divsd %xmm8, %xmm9
    addsd .L_1(%rip), %xmm9      # c3
    movsd .L_03(%rip), %xmm8
    mulsd %xmm9, %xmm8          # a3
    
    movsd %xmm6, %xmm9
    addsd %xmm7, %xmm9
    addsd %xmm8, %xmm9          # sum
    
    divsd %xmm9, %xmm6         # w1_r
    divsd %xmm9, %xmm7         # w2_r
    divsd %xmm9, %xmm8         # w3_r
    
    # Right reconstruction
    # r = w1*(2*s0-7*s1+11*s2)/6 + w2*(-s1+5*s2+2*s3)/6 + w3*(2*s2+5*s3-s4)/6
    movsd %xmm0, %xmm5
    addsd %xmm0, %xmm5
    movsd %xmm1, %xmm9
    mulsd .L_7(%rip), %xmm9
    subsd %xmm9, %xmm5
    movsd %xmm2, %xmm9
    mulsd .L_11(%rip), %xmm9
    addsd %xmm9, %xmm5
    divsd .L_6(%rip), %xmm5
    mulsd %xmm6, %xmm5
    
    movsd %xmm1, %xmm9
    xorpd .L_sign_mask(%rip), %xmm9
    movsd %xmm2, %xmm10
    mulsd .L_5(%rip), %xmm10
    addsd %xmm10, %xmm9
    addsd %xmm3, %xmm9
    addsd %xmm3, %xmm9
    divsd .L_6(%rip), %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm5
    
    movsd %xmm2, %xmm9
    addsd %xmm2, %xmm9
    movsd %xmm3, %xmm10
    mulsd .L_5(%rip), %xmm10
    addsd %xmm10, %xmm9
    subsd %xmm4, %xmm9
    divsd .L_6(%rip), %xmm9
    mulsd %xmm8, %xmm9
    addsd %xmm9, %xmm5
    movsd %xmm5, -80(%rbp)       # r
    
    # Compute left reconstruction weights
    movsd -48(%rbp), %xmm9
    addsd .L_eps36(%rip), %xmm9
    movsd -72(%rbp), %xmm10
    divsd %xmm9, %xmm10
    addsd .L_1(%rip), %xmm10     # c1
    movsd .L_03(%rip), %xmm9
    mulsd %xmm10, %xmm9         # a1_l
    
    movsd -56(%rbp), %xmm10
    addsd .L_eps36(%rip), %xmm10
    movsd -72(%rbp), %xmm11
    divsd %xmm10, %xmm11
    addsd .L_1(%rip), %xmm11     # c2
    movsd .L_06(%rip), %xmm10
    mulsd %xmm11, %xmm10        # a2_l
    
    movsd -64(%rbp), %xmm11
    addsd .L_eps36(%rip), %xmm11
    movsd -72(%rbp), %xmm12
    divsd %xmm11, %xmm12
    addsd .L_1(%rip), %xmm12     # c3
    movsd .L_01(%rip), %xmm11
    mulsd %xmm12, %xmm11        # a3_l
    
    movsd %xmm9, %xmm12
    addsd %xmm10, %xmm12
    addsd %xmm11, %xmm12        # sum_l
    
    divsd %xmm12, %xmm9         # w1_l
    divsd %xmm12, %xmm10        # w2_l
    divsd %xmm12, %xmm11        # w3_l
    
    # Left reconstruction
    movsd %xmm0, %xmm5
    xorpd .L_sign_mask(%rip), %xmm5
    movsd %xmm1, %xmm12
    mulsd .L_5(%rip), %xmm12
    addsd %xmm12, %xmm5
    addsd %xmm2, %xmm5
    addsd %xmm2, %xmm5
    divsd .L_6(%rip), %xmm5
    mulsd %xmm9, %xmm5
    
    movsd %xmm1, %xmm12
    addsd %xmm1, %xmm12
    movsd %xmm2, %xmm13
    mulsd .L_5(%rip), %xmm13
    addsd %xmm13, %xmm12
    subsd %xmm3, %xmm12
    divsd .L_6(%rip), %xmm12
    mulsd %xmm10, %xmm12
    addsd %xmm12, %xmm5
    
    movsd %xmm2, %xmm12
    mulsd .L_11(%rip), %xmm12
    movsd %xmm3, %xmm13
    mulsd .L_7(%rip), %xmm13
    subsd %xmm13, %xmm12
    addsd %xmm4, %xmm12
    addsd %xmm4, %xmm12
    divsd .L_6(%rip), %xmm12
    mulsd %xmm11, %xmm12
    addsd %xmm12, %xmm5
    movsd %xmm5, -88(%rbp)       # l
    
    # Apply flattening
    mov %r8, %rax
    add $1, %rax
    shl $3, %rax
    movsd (%rbx,%rax), %xmm6     # flat[c]
    
    movsd -80(%rbp), %xmm7       # r
    movsd -88(%rbp), %xmm8       # l
    movsd .L_1(%rip), %xmm10
    subsd %xmm6, %xmm10          # 1-flat
    
    movsd %xmm7, %xmm11
    mulsd %xmm6, %xmm11
    movsd %xmm2, %xmm12
    mulsd %xmm10, %xmm12
    addsd %xmm12, %xmm11         # r_flat
    
    movsd %xmm8, %xmm12
    mulsd %xmm6, %xmm12
    movsd %xmm2, %xmm13
    mulsd %xmm10, %xmm13
    addsd %xmm13, %xmm12         # l_flat
    
    # Monotonicity check
    movsd %xmm11, %xmm9
    subsd %xmm2, %xmm9           # r - s2
    movsd %xmm2, %xmm13
    subsd %xmm12, %xmm13         # s2 - l
    mulsd %xmm13, %xmm9
    
    xorpd %xmm13, %xmm13
    ucomisd %xmm13, %xmm9
    ja .L_recon_ok
    
    movsd %xmm2, %xmm11
    movsd %xmm2, %xmm12
    
.L_recon_ok:
    # Store in left and right arrays
    mov %r8, %rax
    add $1, %rax
    imul $56, %rax
    add %r9, %rax
    shl $3, %rax
    
    movsd %xmm12, (%r10,%rax)    # left[c][k]
    movsd %xmm11, (%r11,%rax)    # right[c][k]
    
    inc %r9
    jmp .L_recon_var_loop
    
.L_recon_var_done:
    inc %r8
    jmp .L_recon_loop
    
.L_recon_done:
    
    # Enforce minimum densities and pressures
    mov $-1, %r8
    
.L_enforce_loop:
    cmp %r12, %r8
    jg .L_enforce_done
    
    mov %r8, %rax
    add $1, %rax
    imul $56, %rax
    
    movsd (%r10,%rax), %xmm5
    movsd -16(%rbp), %xmm6
    maxsd %xmm5, %xmm6
    movsd %xmm6, (%r10,%rax)
    
    movsd 32(%r10,%rax), %xmm5
    movsd -24(%rbp), %xmm6
    maxsd %xmm5, %xmm6
    movsd %xmm6, 32(%r10,%rax)
    
    movsd (%r11,%rax), %xmm5
    movsd -16(%rbp), %xmm6
    maxsd %xmm5, %xmm6
    movsd %xmm6, (%r11,%rax)
    
    movsd 32(%r11,%rax), %xmm5
    movsd -24(%rbp), %xmm6
    maxsd %xmm5, %xmm6
    movsd %xmm6, 32(%r11,%rax)
    
    inc %r8
    jmp .L_enforce_loop
    
.L_enforce_done:
    
    # ===== Step 3: Riemann Solver =====
    xor %r8, %r8                 # f = 0
    
.L_riemann_loop:
    cmp %r12, %r8
    jg .L_riemann_done
    
    # Get L = right[f-1], R = left[f]
    mov %r8, %rax
    add $56, %rax                # f-1+1 for storage
    imul $1, %rax
    
    # Actually, right[f-1] is at right + (f-1+1)*56 = right + f*56
    mov %r8, %rax
    imul $56, %rax
    
    movsd (%r11,%rax), %xmm0     # rho_L
    movsd 8(%r11,%rax), %xmm1    # u_L
    movsd 16(%r11,%rax), %xmm2   # v_L
    movsd 24(%r11,%rax), %xmm3   # w_L
    movsd 32(%r11,%rax), %xmm4   # p_L
    movsd 40(%r11,%rax), %xmm5   # gamma_L
    movsd 48(%r11,%rax), %xmm6   # re_L
    
    movsd %xmm0, -96(%rbp)
    movsd %xmm1, -104(%rbp)
    movsd %xmm2, -112(%rbp)
    movsd %xmm3, -120(%rbp)
    movsd %xmm4, -128(%rbp)
    movsd %xmm5, -136(%rbp)
    movsd %xmm6, -144(%rbp)
    
    mov %r8, %rax
    add $1, %rax
    imul $56, %rax
    
    movsd (%r10,%rax), %xmm0     # rho_R
    movsd 8(%r10,%rax), %xmm1    # u_R
    movsd 16(%r10,%rax), %xmm2   # v_R
    movsd 24(%r10,%rax), %xmm3   # w_R
    movsd 32(%r10,%rax), %xmm4   # p_R
    movsd 40(%r10,%rax), %xmm5   # gamma_R
    movsd 48(%r10,%rax), %xmm6   # re_R
    
    movsd %xmm0, -152(%rbp)
    movsd %xmm1, -160(%rbp)
    movsd %xmm2, -168(%rbp)
    movsd %xmm3, -176(%rbp)
    movsd %xmm4, -184(%rbp)
    movsd %xmm5, -192(%rbp)
    movsd %xmm6, -200(%rbp)
    
    # Check for bad states
    movsd -8(%rbp), %xmm7        # tiny
    xor %rcx, %rcx
    
    movsd -96(%rbp), %xmm8
    xorpd %xmm9, %xmm9
    comisd %xmm9, %xmm8
    jbe .L_bad_state
    comisd %xmm7, %xmm8
    jb .L_bad_state
    
    movsd -152(%rbp), %xmm8
    xorpd %xmm9, %xmm9
    comisd %xmm9, %xmm8
    jbe .L_bad_state
    comisd %xmm7, %xmm8
    jb .L_bad_state
    
    movsd -128(%rbp), %xmm8
    xorpd %xmm9, %xmm9
    comisd %xmm9, %xmm8
    jbe .L_bad_state
    comisd %xmm7, %xmm8
    jb .L_bad_state
    
    movsd -184(%rbp), %xmm8
    xorpd %xmm9, %xmm9
    comisd %xmm9, %xmm8
    jbe .L_bad_state
    comisd %xmm7, %xmm8
    jb .L_bad_state
    
    jmp .L_good_state
    
.L_bad_state:
    mov $1, %rcx
    
.L_good_state:
    test %rcx, %rcx
    jnz .L_riemann_zero_flux
    
    # Compute wave speeds
    movsd -136(%rbp), %xmm9
    movsd -128(%rbp), %xmm10
    mulsd %xmm10, %xmm9
    movsd -96(%rbp), %xmm10
    divsd %xmm10, %xmm9
    sqrtsd %xmm9, %xmm9          # c_L
    movsd %xmm9, -208(%rbp)
    
    movsd -192(%rbp), %xmm9
    movsd -184(%rbp), %xmm10
    mulsd %xmm10, %xmm9
    movsd -152(%rbp), %xmm10
    divsd %xmm10, %xmm9
    sqrtsd %xmm9, %xmm9          # c_R
    movsd %xmm9, -216(%rbp)
    
    # SL = min(u_L - c_L, u_R - c_R)
    movsd -104(%rbp), %xmm9
    movsd -208(%rbp), %xmm10
    subsd %xmm10, %xmm9
    
    movsd -160(%rbp), %xmm10
    movsd -216(%rbp), %xmm11
    subsd %xmm11, %xmm10
    
    minsd %xmm10, %xmm9
    movsd %xmm9, -224(%rbp)      # SL
    
    # SR = max(u_L + c_L, u_R + c_R)
    movsd -104(%rbp), %xmm9
    movsd -208(%rbp), %xmm10
    addsd %xmm10, %xmm9
    
    movsd -160(%rbp), %xmm10
    movsd -216(%rbp), %xmm11
    addsd %xmm11, %xmm10
    
    maxsd %xmm10, %xmm9
    movsd %xmm9, -232(%rbp)      # SR
    
    # Check hybrid
    mov -40(%rbp), %rcx
    test %rcx, %rcx
    jz .L_std_riemann
    
    # Check shock
    mov %r8, %rax
    mov -24(%rbp), %rcx
    mov (%rcx,%rax,8), %rcx
    test %rcx, %rcx
    jnz .L_hll_riemann
    
    mov %r8, %rax
    mov -24(%rbp), %rcx
    mov 8(%rcx,%rax,8), %rcx
    test %rcx, %rcx
    jz .L_std_riemann
    
.L_hll_riemann:
    # HLL scheme
    movsd -224(%rbp), %xmm7
    xorpd %xmm9, %xmm9
    comisd %xmm9, %xmm7
    ja .L_compute_f_L
    
    movsd -232(%rbp), %xmm7
    xorpd %xmm9, %xmm9
    comisd %xmm9, %xmm7
    jb .L_compute_f_R
    
    # Compute HLL flux (simplified)
    jmp .L_compute_f_L
    
.L_std_riemann:
    # Standard solver
    movsd -224(%rbp), %xmm7
    xorpd %xmm9, %xmm9
    comisd %xmm9, %xmm7
    ja .L_compute_f_L
    
    jmp .L_compute_f_R
    
.L_riemann_zero_flux:
    xor %r9, %r9
    
.L_zero_loop:
    cmp $5, %r9
    jge .L_riemann_next_face
    
    mov %r8, %rax
    imul $40, %rax
    add %r9, %rax
    shl $3, %rax
    xorpd %xmm9, %xmm9
    movsd %xmm9, (%r15,%rax)
    
    inc %r9
    jmp .L_zero_loop
    
.L_compute_f_L:
    # F_L
    movsd -96(%rbp), %xmm0       # rho_L
    movsd -104(%rbp), %xmm1      # u_L
    movsd -112(%rbp), %xmm2      # v_L
    movsd -120(%rbp), %xmm3      # w_L
    movsd -128(%rbp), %xmm4      # p_L
    movsd -144(%rbp), %xmm5      # re_L
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6           # rho_L*u_L
    movsd %xmm6, -240(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm1, %xmm7
    mulsd %xmm7, %xmm7           # u_L^2
    mulsd %xmm6, %xmm7
    addsd %xmm4, %xmm7           # rho_L*u_L^2 + p_L
    movsd %xmm7, -248(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6           # rho_L*u_L*v_L
    movsd %xmm6, -256(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6           # rho_L*u_L*w_L
    movsd %xmm6, -264(%rbp)
    
    # E_L = 0.5*rho_L*(u_L^2+v_L^2+w_L^2) + re_L
    movsd %xmm1, %xmm6
    mulsd %xmm6, %xmm6           # u_L^2
    movsd %xmm2, %xmm7
    mulsd %xmm7, %xmm7           # v_L^2
    addsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm7, %xmm7           # w_L^2
    addsd %xmm7, %xmm6
    movsd .L_05(%rip), %xmm7
    mulsd %xmm7, %xmm6
    mulsd %xmm0, %xmm6
    addsd %xmm5, %xmm6           # E_L
    
    movsd %xmm6, %xmm7
    addsd %xmm4, %xmm7           # E_L + p_L
    mulsd %xmm1, %xmm7           # (E_L + p_L)*u_L
    movsd %xmm7, -272(%rbp)
    
    jmp .L_store_flux
    
.L_compute_f_R:
    # F_R
    movsd -152(%rbp), %xmm0      # rho_R
    movsd -160(%rbp), %xmm1      # u_R
    movsd -168(%rbp), %xmm2      # v_R
    movsd -176(%rbp), %xmm3      # w_R
    movsd -184(%rbp), %xmm4      # p_R
    movsd -200(%rbp), %xmm5      # re_R
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -240(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm1, %xmm7
    mulsd %xmm7, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm4, %xmm7
    movsd %xmm7, -248(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, -256(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, -264(%rbp)
    
    movsd %xmm1, %xmm6
    mulsd %xmm6, %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    movsd .L_05(%rip), %xmm7
    mulsd %xmm7, %xmm6
    mulsd %xmm0, %xmm6
    addsd %xmm5, %xmm6
    
    movsd %xmm6, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, -272(%rbp)
    
.L_store_flux:
    mov %r8, %rax
    imul $40, %rax
    
    movsd -240(%rbp), %xmm9
    movsd %xmm9, (%r15,%rax)
    
    movsd -248(%rbp), %xmm9
    movsd %xmm9, 8(%r15,%rax)
    
    movsd -256(%rbp), %xmm9
    movsd %xmm9, 16(%r15,%rax)
    
    movsd -264(%rbp), %xmm9
    movsd %xmm9, 24(%r15,%rax)
    
    movsd -272(%rbp), %xmm9
    movsd %xmm9, 32(%r15,%rax)
    
.L_riemann_next_face:
    inc %r8
    jmp .L_riemann_loop
    
.L_riemann_done:
    
    # ===== Step 4: Artificial Viscosity =====
    xor %r8, %r8                 # f = 0
    
.L_visc_loop:
    cmp %r12, %r8
    jg .L_visc_done
    
    # Get u_A and u_B
    mov %r8, %rax
    imul $56, %rax
    movsd 8(%r13,%rax), %xmm0    # u_A
    
    mov %r8, %rax
    add $1, %rax
    imul $56, %rax
    movsd 8(%r13,%rax), %xmm1    # u_B
    
    subsd %xmm0, %xmm1           # u_B - u_A
    xorpd .L_sign_mask(%rip), %xmm1
    xorpd %xmm2, %xmm2
    maxsd %xmm1, %xmm2           # max(-(u_B-u_A), 0)
    
    movsd -32(%rbp), %xmm1
    mulsd %xmm1, %xmm2           # nu
    
    # Get cell A and B states
    mov %r8, %rax
    imul $56, %rax
    
    movsd (%r13,%rax), %xmm3     # rho_A
    movsd 8(%r13,%rax), %xmm4    # u_A
    movsd 16(%r13,%rax), %xmm5   # v_A
    movsd 24(%r13,%rax), %xmm6   # w_A
    movsd 48(%r13,%rax), %xmm7   # re_A
    
    mov %r8, %rax
    add $1, %rax
    imul $56, %rax
    
    movsd (%r13,%rax), %xmm8     # rho_B
    movsd 8(%r13,%rax), %xmm9    # u_B
    movsd 16(%r13,%rax), %xmm10  # v_B
    movsd 24(%r13,%rax), %xmm11  # w_B
    movsd 48(%r13,%rax), %xmm12  # re_B
    
    # Add viscous flux
    # Component 0
    movsd %xmm3, %xmm13
    subsd %xmm8, %xmm13
    mulsd %xmm2, %xmm13
    
    mov %r8, %rax
    imul $40, %rax
    movsd (%r15,%rax), %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm14, (%r15,%rax)
    
    # Component 1
    movsd %xmm3, %xmm13
    mulsd %xmm4, %xmm13
    movsd %xmm8, %xmm14
    mulsd %xmm9, %xmm14
    subsd %xmm14, %xmm13
    mulsd %xmm2, %xmm13
    
    mov %r8, %rax
    imul $40, %rax
    add $8, %rax
    movsd (%r15,%rax), %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm14, (%r15,%rax)
    
    # Component 2
    movsd %xmm3, %xmm13
    mulsd %xmm5, %xmm13
    movsd %xmm8, %xmm14
    mulsd %xmm10, %xmm14
    subsd %xmm14, %xmm13
    mulsd %xmm2, %xmm13
    
    mov %r8, %rax
    imul $40, %rax
    add $16, %rax
    movsd (%r15,%rax), %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm14, (%r15,%rax)
    
    # Component 3
    movsd %xmm3, %xmm13
    mulsd %xmm6, %xmm13
    movsd %xmm8, %xmm14
    mulsd %xmm11, %xmm14
    subsd %xmm14, %xmm13
    mulsd %xmm2, %xmm13
    
    mov %r8, %rax
    imul $40, %rax
    add $24, %rax
    movsd (%r15,%rax), %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm14, (%r15,%rax)
    
    # Component 4 (energy)
    movsd %xmm4, %xmm13
    mulsd %xmm4, %xmm13
    movsd %xmm5, %xmm14
    mulsd %xmm5, %xmm14
    addsd %xmm14, %xmm13
    movsd %xmm6, %xmm14
    mulsd %xmm6, %xmm14
    addsd %xmm14, %xmm13
    movsd .L_05(%rip), %xmm14
    mulsd %xmm14, %xmm13
    mulsd %xmm3, %xmm13
    addsd %xmm7, %xmm13          # C_A[4]
    
    movsd %xmm9, %xmm14
    mulsd %xmm9, %xmm14
    movsd %xmm10, %xmm1
    mulsd %xmm10, %xmm1
    addsd %xmm1, %xmm14
    movsd %xmm11, %xmm1
    mulsd %xmm11, %xmm1
    addsd %xmm1, %xmm14
    movsd .L_05(%rip), %xmm1
    mulsd %xmm1, %xmm14
    mulsd %xmm8, %xmm14
    addsd %xmm12, %xmm14         # C_B[4]
    
    subsd %xmm14, %xmm13
    mulsd %xmm2, %xmm13
    
    mov %r8, %rax
    imul $40, %rax
    add $32, %rax
    movsd (%r15,%rax), %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm14, (%r15,%rax)
    
    inc %r8
    jmp .L_visc_loop
    
.L_visc_done:
    
    # Cleanup
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.data
.align 8
.L_abs_mask:  .quad 0x7fffffffffffffff
.L_sign_mask: .quad 0x8000000000000000
.L_1:         .double 1.0
.L_05:        .double 0.5
.L_025:       .double 0.25
.L_01:        .double 0.1
.L_03:        .double 0.3
.L_06:        .double 0.6
.L_075:       .double 0.75
.L_085:       .double 0.85
.L_13_12:     .double 1.08333333333333
.L_3:         .double 3.0
.L_5:         .double 5.0
.L_6:         .double 6.0
.L_7:         .double 7.0
.L_11:        .double 11.0
.L_eps36:     .double 1e-36
.L_tiny_val:  .double 1e-99
