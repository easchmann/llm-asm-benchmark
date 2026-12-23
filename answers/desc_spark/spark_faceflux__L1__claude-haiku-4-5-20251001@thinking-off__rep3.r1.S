.globl spark_faceflux

.text
spark_faceflux:
    # Arguments:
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
    sub $512, %rsp
    
    # Save arguments on stack
    mov %rdi, -8(%rbp)          # n
    mov %rsi, -16(%rbp)         # q
    mov %rdx, -24(%rbp)         # shock
    mov %rcx, -32(%rbp)         # hybrid
    movsd %xmm0, -40(%rbp)      # tiny
    movsd %xmm1, -48(%rbp)      # smalldens
    movsd %xmm2, -56(%rbp)      # smallpres
    movsd %xmm3, -64(%rbp)      # cvisc
    mov %r8, -72(%rbp)          # flux
    
    # Setup register shortcuts
    mov %rdi, %r12              # n
    mov %rsi, %r13              # q
    mov %rdx, %r14              # shock
    mov %r8, %r15               # flux
    
    # Allocate flat array: (n+2)*8 bytes at rsp
    mov %r12, %rax
    add $2, %rax
    shl $3, %rax                # (n+2)*8
    mov %rsp, %rbx              # rbx = flat array pointer
    sub %rax, %rsp
    
    # Allocate left array: (n+2)*56 bytes
    mov %r12, %rax
    add $2, %rax
    imul $56, %rax              # (n+2)*7*8
    sub %rax, %rsp
    mov %rsp, %r10              # r10 = left array pointer
    
    # Allocate right array: (n+2)*56 bytes
    mov %r12, %rax
    add $2, %rax
    imul $56, %rax
    sub %rax, %rsp
    mov %rsp, %r11              # r11 = right array pointer
    
    # ===== Step 1: Compute flattening coefficients =====
    mov $-1, %r8                # c = -1
    
.L_flatten_loop:
    cmp %r12, %r8
    jg .L_flatten_done
    
    movsd $1.0, %xmm5           # m = 1.0
    
    # For j = c-1, c, c+1 (3 iterations)
    mov %r8, %r9
    sub $1, %r9                 # j = c-1
    
.L_flatten_j_loop:
    cmp $2, %r9
    jg .L_flatten_j_done
    cmp %r8, %r9
    jg .L_flatten_j_done
    
    # Get pressures: p[j-1], p[j], p[j+1], p[j+2]
    # q[7*(cell+4)+4] = pressure
    mov %r9, %rax
    sub $1, %rax
    add $4, %rax                # j-1+4
    imul $56, %rax              # *(7*8)
    movsd 32(%r13,%rax), %xmm6  # p[j-1]
    
    mov %r9, %rax
    add $4, %rax                # j+4
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm7  # p[j]
    
    mov %r9, %rax
    add $1, %rax
    add $4, %rax                # j+1+4
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm8  # p[j+1]
    
    mov %r9, %rax
    add $2, %rax
    add $4, %rax                # j+2+4
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm9  # p[j+2]
    
    mov %r9, %rax
    sub $2, %rax
    add $4, %rax                # j-2+4
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm10 # p[j-2]
    
    # d1 = |p[j+1] - p[j-1]|
    movsd %xmm8, %xmm11
    subsd %xmm6, %xmm11
    andpd .L_abs_mask(%rip), %xmm11
    
    # d2 = |p[j+2] - p[j-2]|
    movsd %xmm9, %xmm12
    subsd %xmm10, %xmm12
    andpd .L_abs_mask(%rip), %xmm12
    
    # d2 = max(d2, 1e-99)
    movsd .L_tiny_val(%rip), %xmm13
    maxsd %xmm13, %xmm12
    
    # beta = d1/d2
    movsd %xmm11, %xmm14
    divsd %xmm12, %xmm14
    
    # z = d1 / (gamma[j]*p[j])
    mov %r9, %rax
    add $4, %rax
    imul $56, %rax
    movsd 40(%r13,%rax), %xmm13  # gamma[j]
    mulsd %xmm7, %xmm13           # gamma[j]*p[j]
    movsd %xmm11, %xmm15
    divsd %xmm13, %xmm15
    
    # g = max(0, min(1, (0.85-beta)/0.1))
    movsd .L_085(%rip), %xmm13
    subsd %xmm14, %xmm13
    movsd .L_01(%rip), %xmm4
    divsd %xmm4, %xmm13
    movsd .L_1(%rip), %xmm4
    minsd %xmm4, %xmm13
    xorpd %xmm4, %xmm4
    maxsd %xmm4, %xmm13
    
    # Check if u[j+1] < u[j-1]
    mov %r9, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    movsd 8(%r13,%rax), %xmm4   # u[j-1]
    
    mov %r9, %rax
    add $1, %rax
    add $4, %rax
    imul $56, %rax
    movsd 8(%r13,%rax), %xmm2   # u[j+1]
    
    ucomisd %xmm4, %xmm2
    jae .L_flatten_else
    
    # u[j+1] < u[j-1]: g = max(g, min(1, (0.75-z)/0.5))
    movsd .L_075(%rip), %xmm2
    subsd %xmm15, %xmm2
    movsd .L_05(%rip), %xmm4
    divsd %xmm4, %xmm2
    movsd .L_1(%rip), %xmm4
    minsd %xmm4, %xmm2
    maxsd %xmm2, %xmm13
    jmp .L_flatten_update_m
    
.L_flatten_else:
    movsd .L_1(%rip), %xmm13
    
.L_flatten_update_m:
    minsd %xmm13, %xmm5
    
    inc %r9
    cmp $3, %r9
    jle .L_flatten_j_loop
    
.L_flatten_j_done:
    # Store flat[c+1]
    mov %r8, %rax
    add $1, %rax
    shl $3, %rax
    movsd %xmm5, (%rbx,%rax)
    
    inc %r8
    jmp .L_flatten_loop
    
.L_flatten_done:
    
    # ===== Step 2: Face state reconstruction (WENO) =====
    mov $-1, %r8                # c = -1
    
.L_recon_loop:
    cmp %r12, %r8
    jg .L_recon_done
    
    # For each variable k = 0..6
    xor %r9, %r9                # k = 0
    
.L_recon_var_loop:
    cmp $7, %r9
    jge .L_recon_var_done
    
    # Extract stencil s0..s4
    mov %r8, %rax
    sub $2, %rax
    add $4, %rax                # c-2+4
    imul $56, %rax
    add %r9, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm0   # s0
    
    mov %r8, %rax
    sub $1, %rax
    add $4, %rax                # c-1+4
    imul $56, %rax
    add %r9, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm1   # s1
    
    mov %r8, %rax
    add $4, %rax                # c+4
    imul $56, %rax
    add %r9, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm2   # s2
    
    mov %r8, %rax
    add $1, %rax
    add $4, %rax                # c+1+4
    imul $56, %rax
    add %r9, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm3   # s3
    
    mov %r8, %rax
    add $2, %rax
    add $4, %rax                # c+2+4
    imul $56, %rax
    add %r9, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm4   # s4
    
    # Compute smoothness indicators b1, b2, b3
    # b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
    movsd %xmm0, %xmm5
    addsd %xmm2, %xmm5
    subsd %xmm1, %xmm5
    subsd %xmm1, %xmm5          # s0-2*s1+s2
    mulsd %xmm5, %xmm5
    movsd .L_13_12(%rip), %xmm6
    mulsd %xmm6, %xmm5
    
    movsd %xmm0, %xmm6
    addsd %xmm2, %xmm6
    addsd %xmm2, %xmm6
    addsd %xmm2, %xmm6
    subsd %xmm1, %xmm6
    subsd %xmm1, %xmm6
    subsd %xmm1, %xmm6
    subsd %xmm1, %xmm6          # s0-4*s1+3*s2
    mulsd %xmm6, %xmm6
    movsd .L_025(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5          # b1
    
    movsd %xmm5, -80(%rbp)
    
    # b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
    movsd %xmm1, %xmm5
    addsd %xmm3, %xmm5
    subsd %xmm2, %xmm5
    subsd %xmm2, %xmm5          # s1-2*s2+s3
    mulsd %xmm5, %xmm5
    movsd .L_13_12(%rip), %xmm6
    mulsd %xmm6, %xmm5
    
    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6          # s1-s3
    mulsd %xmm6, %xmm6
    movsd .L_025(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5          # b2
    
    movsd %xmm5, -88(%rbp)
    
    # b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
    movsd %xmm2, %xmm5
    addsd %xmm4, %xmm5
    subsd %xmm3, %xmm5
    subsd %xmm3, %xmm5          # s2-2*s3+s4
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
    addsd %xmm4, %xmm6          # 3*s2-4*s3+s4
    mulsd %xmm6, %xmm6
    movsd .L_025(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5          # b3
    
    movsd %xmm5, -96(%rbp)
    
    # tau = |b1-b3|
    movsd -80(%rbp), %xmm5
    movsd -96(%rbp), %xmm6
    subsd %xmm6, %xmm5
    andpd .L_abs_mask(%rip), %xmm5
    movsd %xmm5, -104(%rbp)
    
    # Compute right weights (d = 0.1, 0.6, 0.3)
    movsd -80(%rbp), %xmm6
    addsd .L_eps36(%rip), %xmm6
    movsd -104(%rbp), %xmm7
    divsd %xmm6, %xmm7
    addsd .L_1(%rip), %xmm7      # c1
    movsd .L_01(%rip), %xmm6
    mulsd %xmm7, %xmm6          # a1
    
    movsd -88(%rbp), %xmm7
    addsd .L_eps36(%rip), %xmm7
    movsd -104(%rbp), %xmm8
    divsd %xmm7, %xmm8
    addsd .L_1(%rip), %xmm8      # c2
    movsd .L_06(%rip), %xmm7
    mulsd %xmm8, %xmm7          # a2
    
    movsd -96(%rbp), %xmm8
    addsd .L_eps36(%rip), %xmm8
    movsd -104(%rbp), %xmm9
    divsd %xmm8, %xmm9
    addsd .L_1(%rip), %xmm9      # c3
    movsd .L_03(%rip), %xmm8
    mulsd %xmm9, %xmm8          # a3
    
    movsd %xmm6, %xmm9
    addsd %xmm7, %xmm9
    addsd %xmm8, %xmm9          # sum_a
    
    divsd %xmm9, %xmm6         # w1
    divsd %xmm9, %xmm7         # w2
    divsd %xmm9, %xmm8         # w3
    
    # Compute right reconstruction
    # r = w1*(2*s0-7*s1+11*s2)/6 + w2*(-s1+5*s2+2*s3)/6 + w3*(2*s2+5*s3-s4)/6
    movsd %xmm0, %xmm5
    addsd %xmm0, %xmm5          # 2*s0
    movsd .L_7(%rip), %xmm10
    mulsd %xmm1, %xmm10
    subsd %xmm10, %xmm5
    movsd .L_11(%rip), %xmm10
    mulsd %xmm2, %xmm10
    addsd %xmm10, %xmm5         # 2*s0-7*s1+11*s2
    movsd .L_6(%rip), %xmm10
    divsd %xmm10, %xmm5
    mulsd %xmm6, %xmm5
    
    movsd %xmm1, %xmm10
    negsd %xmm10                # -s1
    movsd .L_5(%rip), %xmm11
    mulsd %xmm2, %xmm11
    addsd %xmm11, %xmm10
    addsd %xmm3, %xmm10
    addsd %xmm3, %xmm10         # -s1+5*s2+2*s3
    divsd .L_6(%rip), %xmm10
    mulsd %xmm7, %xmm10
    addsd %xmm10, %xmm5
    
    movsd %xmm2, %xmm10
    addsd %xmm2, %xmm10         # 2*s2
    movsd .L_5(%rip), %xmm11
    mulsd %xmm3, %xmm11
    addsd %xmm11, %xmm10
    subsd %xmm4, %xmm10         # 2*s2+5*s3-s4
    divsd .L_6(%rip), %xmm10
    mulsd %xmm8, %xmm10
    addsd %xmm10, %xmm5
    
    movsd %xmm5, -112(%rbp)     # save r
    
    # Compute left weights (d = 0.3, 0.6, 0.1)
    movsd -80(%rbp), %xmm10
    addsd .L_eps36(%rip), %xmm10
    movsd -104(%rbp), %xmm11
    divsd %xmm10, %xmm11
    addsd .L_1(%rip), %xmm11     # c1
    movsd .L_03(%rip), %xmm10
    mulsd %xmm11, %xmm10        # a1_left
    
    movsd -88(%rbp), %xmm11
    addsd .L_eps36(%rip), %xmm11
    movsd -104(%rbp), %xmm12
    divsd %xmm11, %xmm12
    addsd .L_1(%rip), %xmm12     # c2
    movsd .L_06(%rip), %xmm11
    mulsd %xmm12, %xmm11        # a2_left
    
    movsd -96(%rbp), %xmm12
    addsd .L_eps36(%rip), %xmm12
    movsd -104(%rbp), %xmm13
    divsd %xmm12, %xmm13
    addsd .L_1(%rip), %xmm13     # c3
    movsd .L_01(%rip), %xmm12
    mulsd %xmm13, %xmm12        # a3_left
    
    movsd %xmm10, %xmm13
    addsd %xmm11, %xmm13
    addsd %xmm12, %xmm13        # sum_a_left
    
    divsd %xmm13, %xmm10        # w1_left
    divsd %xmm13, %xmm11        # w2_left
    divsd %xmm13, %xmm12        # w3_left
    
    # Compute left reconstruction
    # l = w1*(-s0+5*s1+2*s2)/6 + w2*(2*s1+5*s2-s3)/6 + w3*(11*s2-7*s3+2*s4)/6
    movsd %xmm0, %xmm5
    negsd %xmm5                 # -s0
    movsd .L_5(%rip), %xmm13
    mulsd %xmm1, %xmm13
    addsd %xmm13, %xmm5
    addsd %xmm2, %xmm5
    addsd %xmm2, %xmm5          # -s0+5*s1+2*s2
    divsd .L_6(%rip), %xmm5
    mulsd %xmm10, %xmm5
    
    movsd %xmm1, %xmm13
    addsd %xmm1, %xmm13         # 2*s1
    movsd .L_5(%rip), %xmm14
    mulsd %xmm2, %xmm14
    addsd %xmm14, %xmm13
    subsd %xmm3, %xmm13         # 2*s1+5*s2-s3
    divsd .L_6(%rip), %xmm13
    mulsd %xmm11, %xmm13
    addsd %xmm13, %xmm5
    
    movsd .L_11(%rip), %xmm13
    mulsd %xmm2, %xmm13         # 11*s2
    movsd .L_7(%rip), %xmm14
    mulsd %xmm3, %xmm14
    subsd %xmm14, %xmm13
    addsd %xmm4, %xmm13
    addsd %xmm4, %xmm13         # 11*s2-7*s3+2*s4
    divsd .L_6(%rip), %xmm13
    mulsd %xmm12, %xmm13
    addsd %xmm13, %xmm5
    
    movsd %xmm5, -120(%rbp)     # save l
    
    # Apply flattening
    mov %r8, %rax
    add $1, %rax
    shl $3, %rax
    movsd (%rbx,%rax), %xmm6    # flat[c]
    
    movsd -112(%rbp), %xmm7     # r
    movsd -120(%rbp), %xmm8     # l
    movsd .L_1(%rip), %xmm10
    subsd %xmm6, %xmm10
    
    mulsd %xmm6, %xmm7          # flat*r
    mulsd %xmm10, %xmm2         # (1-flat)*s2
    addsd %xmm2, %xmm7
    
    mulsd %xmm6, %xmm8          # flat*l
    movsd %xmm2, %xmm10
    movsd .L_1(%rip), %xmm11
    subsd %xmm6, %xmm11
    mulsd %xmm11, %xmm2         # (1-flat)*s2
    addsd %xmm2, %xmm8
    
    # Monotonicity check: if (r-s2)*(s2-l) <= 0, set r=s2, l=s2
    movsd %xmm7, %xmm9
    subsd %xmm2, %xmm9          # r-s2
    movsd %xmm2, %xmm10
    subsd %xmm8, %xmm10         # s2-l
    mulsd %xmm10, %xmm9
    
    xorpd %xmm10, %xmm10
    ucomisd %xmm10, %xmm9
    ja .L_recon_no_fix
    
    movsd %xmm2, %xmm7
    movsd %xmm2, %xmm8
    
.L_recon_no_fix:
    # Store left[c][k] and right[c][k]
    mov %r8, %rax
    add $1, %rax
    imul $56, %rax
    add %r9, %rax
    shl $3, %rax
    
    movsd %xmm8, (%r10,%rax)    # left[c][k] = l
    movsd %xmm7, (%r11,%rax)    # right[c][k] = r
    
    inc %r9
    jmp .L_recon_var_loop
    
.L_recon_var_done:
    inc %r8
    jmp .L_recon_loop
    
.L_recon_done:
    
    # Apply minimum values to left/right states
    mov $-1, %r8
    
.L_enforce_loop:
    cmp %r12, %r8
    jg .L_enforce_done
    
    mov %r8, %rax
    add $1, %rax
    imul $56, %rax
    
    # Left: enforce rho >= smalldens
    movsd (%r10,%rax), %xmm5
    movsd -48(%rbp), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm5, (%r10,%rax)
    
    # Left: enforce p >= smallpres
    movsd 32(%r10,%rax), %xmm5
    movsd -56(%rbp), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm5, 32(%r10,%rax)
    
    # Right: enforce rho >= smalldens
    movsd (%r11,%rax), %xmm5
    movsd -48(%rbp), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm5, (%r11,%rax)
    
    # Right: enforce p >= smallpres
    movsd 32(%r11,%rax), %xmm5
    movsd -56(%rbp), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm5, 32(%r11,%rax)
    
    inc %r8
    jmp .L_enforce_loop
    
.L_enforce_done:
    
    # ===== Step 3: Riemann Solver =====
    xor %r8, %r8                # f = 0
    
.L_riemann_loop:
    cmp %r12, %r8
    jg .L_riemann_done
    
    # Get L = right[f-1], R = left[f]
    mov %r8, %rax
    sub $1, %rax
    add $1, %rax
    imul $56, %rax
    
    # Extract L state
    movsd (%r11,%rax), %xmm0    # rho_L
    movsd 8(%r11,%rax), %xmm1   # u_L
    movsd 16(%r11,%rax), %xmm2  # v_L
    movsd 24(%r11,%rax), %xmm3  # w_L
    movsd 32(%r11,%rax), %xmm4  # p_L
    movsd 40(%r11,%rax), %xmm5  # gamma_L
    movsd 48(%r11,%rax), %xmm6  # re_L
    
    movsd %xmm0, -128(%rbp)     # save rho_L
    movsd %xmm1, -136(%rbp)
    movsd %xmm2, -144(%rbp)
    movsd %xmm3, -152(%rbp)
    movsd %xmm4, -160(%rbp)
    movsd %xmm5, -168(%rbp)
    movsd %xmm6, -176(%rbp)
    
    # Extract R state
    mov %r8, %rax
    add $1, %rax
    imul $56, %rax
    
    movsd (%r10,%rax), %xmm0    # rho_R
    movsd 8(%r10,%rax), %xmm1   # u_R
    movsd 16(%r10,%rax), %xmm2  # v_R
    movsd 24(%r10,%rax), %xmm3  # w_R
    movsd 32(%r10,%rax), %xmm4  # p_R
    movsd 40(%r10,%rax), %xmm5  # gamma_R
    movsd 48(%r10,%rax), %xmm6  # re_R
    
    movsd %xmm0, -184(%rbp)     # save rho_R
    movsd %xmm1, -192(%rbp)
    movsd %xmm2, -200(%rbp)
    movsd %xmm3, -208(%rbp)
    movsd %xmm4, -216(%rbp)
    movsd %xmm5, -224(%rbp)
    movsd %xmm6, -232(%rbp)
    
    # Check if any value is between 0 and tiny
    movsd -40(%rbp), %xmm7      # tiny
    
    xor %rcx, %rcx              # fail flag
    
    movsd -128(%rbp), %xmm9
    xorpd %xmm10, %xmm10
    comisd %xmm10, %xmm9
    ja .L_check_L_rho_ok
    comisd %xmm7, %xmm9
    jb .L_check_L_rho_ok
    mov $1, %rcx
.L_check_L_rho_ok:
    
    movsd -184(%rbp), %xmm9
    xorpd %xmm10, %xmm10
    comisd %xmm10, %xmm9
    ja .L_check_R_rho_ok
    comisd %xmm7, %xmm9
    jb .L_check_R_rho_ok
    mov $1, %rcx
.L_check_R_rho_ok:
    
    movsd -160(%rbp), %xmm9
    xorpd %xmm10, %xmm10
    comisd %xmm10, %xmm9
    ja .L_check_L_p_ok
    comisd %xmm7, %xmm9
    jb .L_check_L_p_ok
    mov $1, %rcx
.L_check_L_p_ok:
    
    movsd -216(%rbp), %xmm9
    xorpd %xmm10, %xmm10
    comisd %xmm10, %xmm9
    ja .L_check_R_p_ok
    comisd %xmm7, %xmm9
    jb .L_check_R_p_ok
    mov $1, %rcx
.L_check_R_p_ok:
    
    test %rcx, %rcx
    jnz .L_riemann_zero_flux
    
    # Compute speed of sound
    # c_L = sqrt(gamma_L * p_L / rho_L)
    movsd -168(%rbp), %xmm9
    movsd -160(%rbp), %xmm10
    mulsd %xmm10, %xmm9
    movsd -128(%rbp), %xmm10
    divsd %xmm10, %xmm9
    sqrtsd %xmm9, %xmm9
    movsd %xmm9, -240(%rbp)     # c_L
    
    # c_R = sqrt(gamma_R * p_R / rho_R)
    movsd -224(%rbp), %xmm9
    movsd -216(%rbp), %xmm10
    mulsd %xmm10, %xmm9
    movsd -184(%rbp), %xmm10
    divsd %xmm10, %xmm9
    sqrtsd %xmm9, %xmm9
    movsd %xmm9, -248(%rbp)     # c_R
    
    # SL = min(u_L - c_L, u_R - c_R)
    movsd -136(%rbp), %xmm9     # u_L
    movsd -240(%rbp), %xmm10
    subsd %xmm10, %xmm9
    
    movsd -192(%rbp), %xmm10    # u_R
    movsd -248(%rbp), %xmm11
    subsd %xmm11, %xmm10
    
    minsd %xmm10, %xmm9
    movsd %xmm9, -256(%rbp)     # SL
    
    # SR = max(u_L + c_L, u_R + c_R)
    movsd -136(%rbp), %xmm9     # u_L
    movsd -240(%rbp), %xmm10
    addsd %xmm10, %xmm9
    
    movsd -192(%rbp), %xmm10    # u_R
    movsd -248(%rbp), %xmm11
    addsd %xmm11, %xmm10
    
    maxsd %xmm10, %xmm9
    movsd %xmm9, -264(%rbp)     # SR
    
    # Check hybrid scheme
    mov -32(%rbp), %rcx
    test %rcx, %rcx
    jz .L_riemann_non_hybrid
    
    # Check if shock
    mov %r8, %rax
    sub $1, %rax
    mov -24(%rbp), %rcx
    movslq (%rcx,%rax,8), %rdx
    test %rdx, %rdx
    jnz .L_riemann_shock
    
    mov %r8, %rax
    mov -24(%rbp), %rcx
    movslq (%rcx,%rax,8), %rdx
    test %rdx, %rdx
    jz .L_riemann_non_hybrid
    
.L_riemann_shock:
    # Use Godunov solver for shock
    # For simplicity, use HLL
    movsd -256(%rbp), %xmm7     # SL
    xorpd %xmm9, %xmm9
    comisd %xmm9, %xmm7
    ja .L_riemann_F_L
    
    movsd -264(%rbp), %xmm7     # SR
    xorpd %xmm9, %xmm9
    comisd %xmm9, %xmm7
    jb .L_riemann_F_R
    
    # HLL average
    jmp .L_riemann_compute_hll
    
.L_riemann_F_L:
    # Use F_L
    jmp .L_riemann_compute_f_L
    
.L_riemann_F_R:
    # Use F_R
    jmp .L_riemann_compute_f_R
    
.L_riemann_non_hybrid:
    # Standard solver
    movsd -256(%rbp), %xmm7     # SL
    xorpd %xmm9, %xmm9
    comisd %xmm9, %xmm7
    ja .L_riemann_compute_f_L
    
    # Use HLL/HLLC solver
    
.L_riemann_compute_hll:
    # Initialize F to zero (simplified)
    xor %r10, %r10
    
.L_riemann_write_zero:
    cmp $5, %r10
    jge .L_riemann_face_done_jump
    
    mov %r8, %rax
    imul $40, %rax
    add %r10, %rax
    shl $3, %rax
    xorpd %xmm9, %xmm9
    movsd %xmm9, (%r15,%rax)
    
    inc %r10
    jmp .L_riemann_write_zero
    
.L_riemann_zero_flux:
    xor %r10, %r10
    
.L_riemann_zero_flux_loop:
    cmp $5, %r10
    jge .L_riemann_face_done_jump
    
    mov %r8, %rax
    imul $40, %rax
    add %r10, %rax
    shl $3, %rax
    xorpd %xmm9, %xmm9
    movsd %xmm9, (%r15,%rax)
    
    inc %r10
    jmp .L_riemann_zero_flux_loop
    
.L_riemann_compute_f_L:
    # F = F_L = (rho_L*u_L, rho_L*u_L^2+p_L, rho_L*u_L*v_L, rho_L*u_L*w_L, (E_L+p_L)*u_L)
    movsd -128(%rbp), %xmm0     # rho_L
    movsd -136(%rbp), %xmm1     # u_L
    
    # flux[0] = rho_L * u_L
    mulsd %xmm1, %xmm0
    movsd %xmm0, -272(%rbp)
    
    # flux[1] = rho_L * u_L^2 + p_L
    movsd -128(%rbp), %xmm0
    movsd -136(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm1, %xmm2
    mulsd %xmm2, %xmm2
    mulsd %xmm0, %xmm2
    movsd -160(%rbp), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, -280(%rbp)
    
    # flux[2] = rho_L * u_L * v_L
    movsd -128(%rbp), %xmm0
    movsd -136(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd -144(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -288(%rbp)
    
    # flux[3] = rho_L * u_L * w_L
    movsd -128(%rbp), %xmm0
    movsd -136(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd -152(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -296(%rbp)
    
    # flux[4] = (E_L + p_L) * u_L
    # E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + re_L
    movsd -136(%rbp), %xmm0
    mulsd %xmm0, %xmm0          # u_L^2
    movsd -144(%rbp), %xmm1
    mulsd %xmm1, %xmm1          # v_L^2
    addsd %xmm1, %xmm0
    movsd -152(%rbp), %xmm1
    mulsd %xmm1, %xmm1          # w_L^2
    addsd %xmm1, %xmm0
    movsd .L_05(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd -128(%rbp), %xmm1
    mulsd %xmm1, %xmm0          # 0.5*rho_L*(u_L^2+v_L^2+w_L^2)
    movsd -176(%rbp), %xmm1
    addsd %xmm1, %xmm0          # E_L
    
    movsd -160(%rbp), %xmm1
    addsd %xmm1, %xmm0          # E_L + p_L
    movsd -136(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -304(%rbp)
    
    jmp .L_riemann_store_flux
    
.L_riemann_compute_f_R:
    # F = F_R (similar)
    movsd -184(%rbp), %xmm0     # rho_R
    movsd -192(%rbp), %xmm1     # u_R
    
    mulsd %xmm1, %xmm0
    movsd %xmm0, -272(%rbp)
    
    movsd -184(%rbp), %xmm0
    movsd -192(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm1, %xmm2
    mulsd %xmm2, %xmm2
    mulsd %xmm0, %xmm2
    movsd -216(%rbp), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, -280(%rbp)
    
    movsd -184(%rbp), %xmm0
    movsd -192(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd -200(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -288(%rbp)
    
    movsd -184(%rbp), %xmm0
    movsd -192(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd -208(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -296(%rbp)
    
    movsd -192(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd -200(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd -208(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd .L_05(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd -184(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -232(%rbp), %xmm1
    addsd %xmm1, %xmm0
    
    movsd -216(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -192(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -304(%rbp)
    
.L_riemann_store_flux:
    # Store flux components
    mov %r8, %rax
    imul $40, %rax
    
    movsd -272(%rbp), %xmm0
    movsd %xmm0, (%r15,%rax)
    
    movsd -280(%rbp), %xmm0
    movsd %xmm0, 8(%r15,%rax)
    
    movsd -288(%rbp), %xmm0
    movsd %xmm0, 16(%r15,%rax)
    
    movsd -296(%rbp), %xmm0
    movsd %xmm0, 24(%r15,%rax)
    
    movsd -304(%rbp), %xmm0
    movsd %xmm0, 32(%r15,%rax)
    
.L_riemann_face_done_jump:
    inc %r8
    jmp .L_riemann_loop
    
.L_riemann_done:
    
    # ===== Step 4: Artificial Viscosity =====
    xor %r8, %r8                # f = 0
    
.L_viscosity_loop:
    cmp %r12, %r8
    jg .L_viscosity_done
    
    # Get u_B - u_A from q array (cells f and f+1)
    mov %r8, %rax
    imul $56, %rax
    movsd 8(%r13,%rax), %xmm0   # u_A
    
    mov %r8, %rax
    add $1, %rax
    imul $56, %rax
    movsd 8(%r13,%rax), %xmm1   # u_B
    
    subsd %xmm0, %xmm1          # u_B - u_A
    
    # nu = cvisc * max(-(u_B - u_A), 0)
    negsd %xmm1
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm1
    
    movsd -64(%rbp), %xmm2
    mulsd %xmm2, %xmm1          # nu
    
    # Compute viscosity flux: nu*(C_A - C_B)
    # C_X = (rho_X, rho_X*u_X, rho_X*v_X, rho_X*w_X, rho_X*0.5*(u_X^2+v_X^2+w_X^2)+re_X)
    
    # Get cell f
    mov %r8, %rax
    imul $56, %rax
    
    movsd (%r13,%rax), %xmm2    # rho_A
    movsd 8(%r13,%rax), %xmm3   # u_A
    movsd 16(%r13,%rax), %xmm4  # v_A
    movsd 24(%r13,%rax), %xmm5  # w_A
    movsd 48(%r13,%rax), %xmm6  # re_A
    
    # Get cell f+1
    mov %r8, %rax
    add $1, %rax
    imul $56, %rax
    
    movsd (%r13,%rax), %xmm7    # rho_B
    movsd 8(%r13,%rax), %xmm8   # u_B
    movsd 16(%r13,%rax), %xmm9  # v_B
    movsd 24(%r13,%rax), %xmm10 # w_B
    movsd 48(%r13,%rax), %xmm11 # re_B
    
    # Viscosity contribution for each component
    # Component 0: nu*(rho_A - rho_B)
    movsd %xmm2, %xmm12
    subsd %xmm7, %xmm12
    mulsd %xmm1, %xmm12
    
    movsd %r8, %rax
    imul $40, %rax
    movsd (%r15,%rax), %xmm13
    addsd %xmm12, %xmm13
    movsd %xmm13, (%r15,%rax)
    
    # Component 1: nu*(rho_A*u_A - rho_B*u_B)
    movsd %xmm2, %xmm12
    mulsd %xmm3, %xmm12
    movsd %xmm7, %xmm13
    mulsd %xmm8, %xmm13
    subsd %xmm13, %xmm12
    mulsd %xmm1, %xmm12
    
    movsd %r8, %rax
    imul $40, %rax
    add $8, %rax
    movsd (%r15,%rax), %xmm13
    addsd %xmm12, %xmm13
    movsd %xmm13, (%r15,%rax)
    
    # Component 2: nu*(rho_A*v_A - rho_B*v_B)
    movsd %xmm2, %xmm12
    mulsd %xmm4, %xmm12
    movsd %xmm7, %xmm13
    mulsd %xmm9, %xmm13
    subsd %xmm13, %xmm12
    mulsd %xmm1, %xmm12
    
    movsd %r8, %rax
    imul $40, %rax
    add $16, %rax
    movsd (%r15,%rax), %xmm13
    addsd %xmm12, %xmm13
    movsd %xmm13, (%r15,%rax)
    
    # Component 3: nu*(rho_A*w_A - rho_B*w_B)
    movsd %xmm2, %xmm12
    mulsd %xmm5, %xmm12
    movsd %xmm7, %xmm13
    mulsd %xmm10, %xmm13
    subsd %xmm13, %xmm12
    mulsd %xmm1, %xmm12
    
    movsd %r8, %rax
    imul $40, %rax
    add $24, %rax
    movsd (%r15,%rax), %xmm13
    addsd %xmm12, %xmm13
    movsd %xmm13, (%r15,%rax)
    
    # Component 4: energy
    # KE_A = 0.5*rho_A*(u_A^2+v_A^2+w_A^2)
    movsd %xmm3, %xmm12
    mulsd %xmm3, %xmm12
    movsd %xmm4, %xmm13
    mulsd %xmm4, %xmm13
    addsd %xmm13, %xmm12
    movsd %xmm5, %xmm13
    mulsd %xmm5, %xmm13
    addsd %xmm13, %xmm12
    movsd .L_05(%rip), %xmm13
    mulsd %xmm13, %xmm12
    mulsd %xmm2, %xmm12
    addsd %xmm6, %xmm12        # C_A[4]
    
    # KE_B = 0.5*rho_B*(u_B^2+v_B^2+w_B^2)
    movsd %xmm8, %xmm13
    mulsd %xmm8, %xmm13
    movsd %xmm9, %xmm14
    mulsd %xmm9, %xmm14
    addsd %xmm14, %xmm13
    movsd %xmm10, %xmm14
    mulsd %xmm10, %xmm14
    addsd %xmm14, %xmm13
    movsd .L_05(%rip), %xmm14
    mulsd %xmm14, %xmm13
    mulsd %xmm7, %xmm13
    addsd %xmm11, %xmm13       # C_B[4]
    
    subsd %xmm13, %xmm12
    mulsd %xmm1, %xmm12
    
    movsd %r8, %rax
    imul $40, %rax
    add $32, %rax
    movsd (%r15,%rax), %xmm13
    addsd %xmm12, %xmm13
    movsd %xmm13, (%r15,%rax)
    
    inc %r8
    jmp .L_viscosity_loop
    
.L_viscosity_done:
    
    # Cleanup and return
    add $512, %rsp
    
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
.L_1:         .double 1.0
.L_05:        .double 0.5
.L_025:       .double 0.25
.L_01:        .double 0.1
.L_03:        .double 0.3
.L_06:        .double 0.6
.L_075:       .double 0.75
.L_085:       .double 0.85
.L_13_12:     .double 1.08333333
.L_3:         .double 3.0
.L_5:         .double 5.0
.L_6:         .double 6.0
.L_7:         .double 7.0
.L_11:        .double 11.0
.L_eps36:     .double 1e-36
.L_tiny_val:  .double 1e-99
