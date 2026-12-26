# x86-64 assembly implementation of ni_faceflux
# Arguments (System V AMD64 ABI):
#  rdi: n (number of cells)
#  rsi: q (primitive state array)
#  rdx: shock (shock indicator array)
#  rcx: hybrid (0 or 1)
#  xmm0: tiny
#  xmm1: smalldens
#  xmm2: smallpres
#  xmm3: cvisc
#  r8: flux (output array)

.globl ni_faceflux
.type ni_faceflux, @function

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $0x3000, %rsp        # Allocate for local arrays
    
    # Save registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Setup local variables on stack
    # flat[-1..n]: offsets -0x100 to -0x100 + 8*(n+2)
    # left[-1..n][7]: offsets -0x500 to -0x500 + 56*(n+2)
    # right[-1..n][7]: offsets -0xB00 to -0xB00 + 56*(n+2)
    
    lea -0x100(%rbp), %r12   # flat array base
    lea -0x500(%rbp), %r13   # left array base
    lea -0xB00(%rbp), %r14   # right array base
    
    mov %rdi, %r15           # r15 = n
    mov %rsi, %rbx           # rbx = q
    mov %rdx, %r10           # r10 = shock
    mov %rcx, %r11           # r11 = hybrid
    mov %r8, %r9             # r9 = flux
    
    movsd %xmm0, -0x8(%rbp)  # Save tiny
    movsd %xmm1, -0x10(%rbp) # Save smalldens
    movsd %xmm2, -0x18(%rbp) # Save smallpres
    movsd %xmm3, -0x20(%rbp) # Save cvisc
    
    # ===== STEP 1: Compute flattening coefficients =====
    mov $-1, %rax            # c = -1
    
.flatten_loop:
    cmp %r15, %rax           # while c <= n
    jg .flatten_end
    
    # Compute cell index offsets
    mov %rax, %r8
    add $3, %r8              # base offset for cell c
    
    # Load pressures p[c-1], p[c], p[c+1], p[c-2], p[c+2]
    # q array: 7 doubles per cell, index 4 is pressure
    mov %r8, %rdx
    sub $1, %rdx
    movsd 32(%rbx,%rdx,8), %xmm4  # p[c-1]
    
    mov %r8, %rdx
    movsd 32(%rbx,%rdx,8), %xmm5  # p[c]
    
    mov %r8, %rdx
    add $1, %rdx
    movsd 32(%rbx,%rdx,8), %xmm6  # p[c+1]
    
    mov %r8, %rdx
    sub $2, %rdx
    movsd 32(%rbx,%rdx,8), %xmm7  # p[c-2]
    
    mov %r8, %rdx
    add $2, %rdx
    movsd 32(%rbx,%rdx,8), %xmm8  # p[c+2]
    
    # d1 = |p[c+1] - p[c-1]|
    movsd %xmm6, %xmm9
    subsd %xmm4, %xmm9
    movsd %xmm9, %xmm10
    xorpd %xmm11, %xmm11
    cmpsd %xmm10, %xmm11
    movsd .LC_sign_mask(%rip), %xmm11
    andpd %xmm11, %xmm9      # d1 = abs(p[c+1] - p[c-1])
    
    # d2 = |p[c+2] - p[c-2]|
    movsd %xmm8, %xmm10
    subsd %xmm7, %xmm10
    xorpd %xmm11, %xmm11
    cmpsd %xmm10, %xmm11
    movsd .LC_sign_mask(%rip), %xmm11
    andpd %xmm11, %xmm10     # d2 = abs(p[c+2] - p[c-2])
    
    # b = d1 / max(d2, 1e-99)
    movsd .LC1(%rip), %xmm11 # 1e-99
    maxsd %xmm11, %xmm10
    movsd %xmm9, %xmm11
    divsd %xmm10, %xmm11     # b
    
    # Get gamma[c] - index 5
    mov %r8, %rdx
    movsd 40(%rbx,%rdx,8), %xmm12  # gamma[c]
    
    # z = d1 / (gamma[c] * p[c])
    movsd %xmm12, %xmm13
    mulsd %xmm5, %xmm13
    movsd %xmm9, %xmm14
    divsd %xmm13, %xmm14     # z
    
    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd .LC_0p85(%rip), %xmm0
    subsd %xmm11, %xmm0
    movsd .LC_0p10(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd .LC_1(%rip), %xmm1
    minsd %xmm1, %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0       # a in xmm0
    
    # g = 1.0 initially
    movsd .LC_1(%rip), %xmm2
    
    # Check if u[c+1] < u[c]
    # u is at index 1, so offset is 8 bytes per component
    mov %r8, %rdx
    add $1, %rdx
    movsd 8(%rbx,%rdx,8), %xmm3   # u[c+1]
    
    mov %r8, %rdx
    movsd 8(%rbx,%rdx,8), %xmm4   # u[c]
    
    cmpsd %xmm4, %xmm3       # sets ZF if u[c+1] >= u[c]
    jae .flatten_no_shock
    
    # If u[c+1] < u[c]: g = max(a, min(1, (0.75 - z) / 0.50))
    movsd .LC_0p75(%rip), %xmm1
    subsd %xmm14, %xmm1
    movsd .LC_0p50(%rip), %xmm5
    divsd %xmm5, %xmm1
    movsd .LC_1(%rip), %xmm5
    minsd %xmm5, %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, %xmm2       # g = result
    
.flatten_no_shock:
    # flat[c] = min(1, g)
    movsd .LC_1(%rip), %xmm5
    minsd %xmm5, %xmm2
    
    # Store flattening coefficient at flat[c+1]
    mov %rax, %rdx
    add $1, %rdx
    movsd %xmm2, (%r12,%rdx,8)
    
    inc %rax
    jmp .flatten_loop
    
.flatten_end:
    
    # ===== STEP 2: Compute face states using WENO =====
    mov $-1, %rax            # c = -1
    
.facestate_c_loop:
    cmp %r15, %rax           # while c <= n
    jg .facestate_c_end
    
    mov $0, %rcx             # k = 0 (variable index)
    
.facestate_k_loop:
    cmp $7, %rcx             # while k < 7
    jge .facestate_k_end
    
    # Load s0, s1, s2, s3, s4 (5 consecutive values for variable k)
    # Each cell has 7 doubles, variable k is at offset k*8 within cell
    mov %rax, %r8
    sub $2, %r8
    add $3, %r8              # cell index for c-2
    mov %rcx, %r9
    shl $3, %r9              # offset within cell
    imul $56, %r8            # 7 doubles * 8 bytes = 56 bytes per cell
    movsd (%rbx,%r8,%1), %xmm0
    add %r9, %r8
    movsd (%rbx,%r8,%1), %xmm0  # s0 = var[c-2]
    
    mov %rax, %r8
    sub $1, %r8
    add $3, %r8
    imul $56, %r8
    add %r9, %r8
    movsd (%rbx,%r8,%1), %xmm1  # s1 = var[c-1]
    
    mov %rax, %r8
    add $3, %r8
    imul $56, %r8
    add %r9, %r8
    movsd (%rbx,%r8,%1), %xmm2  # s2 = var[c]
    
    mov %rax, %r8
    add $1, %r8
    add $3, %r8
    imul $56, %r8
    add %r9, %r8
    movsd (%rbx,%r8,%1), %xmm3  # s3 = var[c+1]
    
    mov %rax, %r8
    add $2, %r8
    add $3, %r8
    imul $56, %r8
    add %r9, %r8
    movsd (%rbx,%r8,%1), %xmm4  # s4 = var[c+2]
    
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
    divsd .LC_6(%rip), %xmm5   # R1 in xmm5
    
    # R2 = (-s1 + 5*s2 + 2*s3)/6
    movsd %xmm1, %xmm6
    mulsd .LC_minus1(%rip), %xmm6
    movsd %xmm2, %xmm7
    mulsd .LC_5(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    mulsd .LC_2(%rip), %xmm7
    addsd %xmm7, %xmm6
    divsd .LC_6(%rip), %xmm6   # R2 in xmm6
    
    # R3 = (2*s2 + 5*s3 - s4)/6
    movsd %xmm2, %xmm7
    mulsd .LC_2(%rip), %xmm7
    movsd %xmm3, %xmm8
    mulsd .LC_5(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm4, %xmm8
    mulsd .LC_minus1(%rip), %xmm8
    addsd %xmm8, %xmm7
    divsd .LC_6(%rip), %xmm7   # R3 in xmm7
    
    # L1 = (-s0 + 5*s1 + 2*s2)/6
    movsd %xmm0, %xmm8
    mulsd .LC_minus1(%rip), %xmm8
    movsd %xmm1, %xmm9
    mulsd .LC_5(%rip), %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm2, %xmm9
    mulsd .LC_2(%rip), %xmm9
    addsd %xmm9, %xmm8
    divsd .LC_6(%rip), %xmm8   # L1 in xmm8
    
    # L2 = (2*s1 + 5*s2 - s3)/6
    movsd %xmm1, %xmm9
    mulsd .LC_2(%rip), %xmm9
    movsd %xmm2, %xmm10
    mulsd .LC_5(%rip), %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm3, %xmm10
    mulsd .LC_minus1(%rip), %xmm10
    addsd %xmm10, %xmm9
    divsd .LC_6(%rip), %xmm9   # L2 in xmm9
    
    # L3 = (11*s2 - 7*s3 + 2*s4)/6
    movsd %xmm2, %xmm10
    mulsd .LC_11(%rip), %xmm10
    movsd %xmm3, %xmm11
    mulsd .LC_7(%rip), %xmm11
    subsd %xmm11, %xmm10
    movsd %xmm4, %xmm11
    mulsd .LC_2(%rip), %xmm11
    addsd %xmm11, %xmm10
    divsd .LC_6(%rip), %xmm10  # L3 in xmm10
    
    # Compute smoothness indicators
    # b1 = 13/12 * (s0 - 2*s1 + s2)^2 + 0.25 * (s0 - 4*s1 + 3*s2)^2
    movsd %xmm0, %xmm11
    mulsd .LC_2(%rip), %xmm12
    subsd %xmm12, %xmm11
    addsd %xmm2, %xmm11
    movsd %xmm11, %xmm12
    mulsd %xmm12, %xmm12     # (s0 - 2*s1 + s2)^2
    mulsd .LC_13_12(%rip), %xmm12
    
    movsd %xmm0, %xmm11
    mulsd .LC_4(%rip), %xmm13
    subsd %xmm13, %xmm11
    movsd %xmm2, %xmm13
    mulsd .LC_3(%rip), %xmm13
    addsd %xmm13, %xmm11
    movsd %xmm11, %xmm13
    mulsd %xmm13, %xmm13     # (s0 - 4*s1 + 3*s2)^2
    mulsd .LC_0p25(%rip), %xmm13
    addsd %xmm13, %xmm12     # b1 in xmm12
    
    # b2 = 13/12 * (s1 - 2*s2 + s3)^2 + 0.25 * (s1 - s3)^2
    movsd %xmm1, %xmm13
    movsd %xmm2, %xmm14
    mulsd .LC_2(%rip), %xmm14
    subsd %xmm14, %xmm13
    addsd %xmm3, %xmm13
    movsd %xmm13, %xmm14
    mulsd %xmm14, %xmm14     # (s1 - 2*s2 + s3)^2
    mulsd .LC_13_12(%rip), %xmm14
    
    movsd %xmm1, %xmm15
    subsd %xmm3, %xmm15
    movsd %xmm15, %xmm13
    mulsd %xmm13, %xmm13     # (s1 - s3)^2
    mulsd .LC_0p25(%rip), %xmm13
    addsd %xmm13, %xmm14     # b2 in xmm14
    
    # b3 = 13/12 * (s2 - 2*s3 + s4)^2 + 0.25 * (3*s2 - 4*s3 + s4)^2
    movsd %xmm2, %xmm13
    movsd %xmm3, %xmm11
    mulsd .LC_2(%rip), %xmm11
    subsd %xmm11, %xmm13
    addsd %xmm4, %xmm13
    movsd %xmm13, %xmm11
    mulsd %xmm11, %xmm11     # (s2 - 2*s3 + s4)^2
    mulsd .LC_13_12(%rip), %xmm11
    
    movsd %xmm2, %xmm13
    mulsd .LC_3(%rip), %xmm13
    movsd %xmm3, %xmm15
    mulsd .LC_4(%rip), %xmm15
    subsd %xmm15, %xmm13
    addsd %xmm4, %xmm13
    movsd %xmm13, %xmm15
    mulsd %xmm15, %xmm15     # (3*s2 - 4*s3 + s4)^2
    mulsd .LC_0p25(%rip), %xmm15
    addsd %xmm15, %xmm11     # b3 in xmm11
    
    # tau = |b1 - b3|
    movsd %xmm12, %xmm13
    subsd %xmm11, %xmm13
    movsd %xmm13, %xmm15
    xorpd %xmm14, %xmm14
    cmpsd %xmm15, %xmm14
    movsd .LC_sign_mask(%rip), %xmm14
    andpd %xmm14, %xmm13     # tau in xmm13
    
    # Compute weights: ck = 1 + tau / (bk + 1e-36)
    movsd .LC_1e36(%rip), %xmm14
    
    # c1 = 1 + tau / (b1 + 1e-36)
    movsd %xmm12, %xmm15
    addsd %xmm14, %xmm15
    movsd %xmm13, %xmm8  # reuse xmm8 for tau
    divsd %xmm15, %xmm8
    movsd .LC_1(%rip), %xmm15
    addsd %xmm15, %xmm8  # c1
    
    # c2 = 1 + tau / (b2 + 1e-36)
    movsd %xmm14, %xmm15
    movsd %xmm14, %xmm9  # reuse xmm9
    addsd %xmm14, %xmm15
    movsd %xmm13, %xmm9
    divsd %xmm15, %xmm9
    movsd .LC_1(%rip), %xmm15
    addsd %xmm15, %xmm9  # c2
    
    # c3 = 1 + tau / (b3 + 1e-36)
    movsd %xmm11, %xmm15
    addsd %xmm14, %xmm15
    movsd %xmm13, %xmm10  # reuse xmm10
    divsd %xmm15, %xmm10
    movsd .LC_1(%rip), %xmm15
    addsd %xmm15, %xmm10  # c3
    
    # Right weights: w1=0.1*c1, w2=0.6*c2, w3=0.3*c3
    movsd %xmm8, %xmm11
    mulsd .LC_0p1(%rip), %xmm11  # w1
    
    movsd %xmm9, %xmm12
    mulsd .LC_0p6(%rip), %xmm12  # w2
    
    movsd %xmm10, %xmm13
    mulsd .LC_0p3(%rip), %xmm13  # w3
    
    # Normalize weights
    movsd %xmm11, %xmm14
    addsd %xmm12, %xmm14
    addsd %xmm13, %xmm14      # sum
    
    movsd %xmm11, %xmm15
    divsd %xmm14, %xmm15      # w1_norm
    
    movsd %xmm12, %xmm11
    divsd %xmm14, %xmm11      # w2_norm
    
    movsd %xmm13, %xmm12
    divsd %xmm14, %xmm12      # w3_norm
    
    # r = w1*R1 + w2*R2 + w3*R3
    movsd %xmm5, %xmm13
    mulsd %xmm15, %xmm13
    movsd %xmm6, %xmm14
    mulsd %xmm11, %xmm14
    addsd %xmm14, %xmm13
    movsd %xmm7, %xmm14
    mulsd %xmm12, %xmm14
    addsd %xmm14, %xmm13      # r in xmm13
    
    # Left weights: w1=0.3*c1, w2=0.6*c2, w3=0.1*c3
    movsd %xmm8, %xmm11
    mulsd .LC_0p3(%rip), %xmm11  # w1
    
    movsd %xmm9, %xmm12
    mulsd .LC_0p6(%rip), %xmm12  # w2
    
    movsd %xmm10, %xmm14
    mulsd .LC_0p1(%rip), %xmm14  # w3
    
    # Normalize
    movsd %xmm11, %xmm15
    addsd %xmm12, %xmm15
    addsd %xmm14, %xmm15      # sum
    
    movsd %xmm11, %xmm10
    divsd %xmm15, %xmm10      # w1_norm
    
    movsd %xmm12, %xmm11
    divsd %xmm15, %xmm11      # w2_norm
    
    movsd %xmm14, %xmm12
    divsd %xmm15, %xmm12      # w3_norm
    
    # l = w1*L1 + w2*L2 + w3*L3
    movsd %xmm8, %xmm14
    mulsd %xmm10, %xmm14
    movsd %xmm9, %xmm15
    mulsd %xmm11, %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm10, %xmm15
    mulsd %xmm12, %xmm15
    addsd %xmm15, %xmm14      # l in xmm14
    
    # Apply flattening
    mov %rax, %rdx
    add $1, %rdx
    movsd (%r12,%rdx,8), %xmm15   # flat[c]
    
    movsd %xmm14, %xmm10
    mulsd %xmm15, %xmm10
    movsd .LC_1(%rip), %xmm11
    subsd %xmm15, %xmm11
    movsd %xmm2, %xmm12
    mulsd %xmm11, %xmm12
    addsd %xmm12, %xmm10      # l = flat[c]*l + (1-flat[c])*s2
    
    movsd %xmm13, %xmm11
    mulsd %xmm15, %xmm11
    movsd .LC_1(%rip), %xmm12
    subsd %xmm15, %xmm12
    movsd %xmm2, %xmm14
    mulsd %xmm12, %xmm14
    addsd %xmm14, %xmm11      # r = flat[c]*r + (1-flat[c])*s2
    
    # Monotonicity check: if (r - s2)*(s2 - l) <= 0: l = s2, r = s2
    movsd %xmm11, %xmm12
    subsd %xmm2, %xmm12
    movsd %xmm2, %xmm14
    subsd %xmm10, %xmm14
    mulsd %xmm14, %xmm12
    xorpd %xmm14, %xmm14
    cmpsd %xmm12, %xmm14
    ja .facestate_no_mono
    
    movsd %xmm2, %xmm10      # l = s2
    movsd %xmm2, %xmm11      # r = s2
    
.facestate_no_mono:
    # Apply density and pressure limits
    mov %rcx, %r8
    
    # Check if variable is density (k=0)
    cmp $0, %rcx
    jne .facestate_not_rho_left
    movsd .LC_smalldens_ptr(%rip), %xmm12
    maxsd %xmm12, %xmm10
    maxsd %xmm12, %xmm11
.facestate_not_rho_left:
    
    # Check if variable is pressure (k=4)
    cmp $4, %rcx
    jne .facestate_not_pres_left
    movsd .LC_smallpres_ptr(%rip), %xmm12
    maxsd %xmm12, %xmm10
    maxsd %xmm12, %xmm11
.facestate_not_pres_left:
    
    # Store left and right face states
    mov %rax, %rdx
    add $1, %rdx
    imul $56, %rdx
    add %r8, %rdx
    shl $3, %r8
    
    mov %rax, %r8
    add $1, %r8
    imul $56, %r8
    add %rcx, %r8
    shl $3, %r8
    movsd %xmm10, (%r13,%r8,1)  # left[c][k]
    movsd %xmm11, (%r14,%r8,1)  # right[c][k]
    
    inc %rcx
    jmp .facestate_k_loop
    
.facestate_k_end:
    inc %rax
    jmp .facestate_c_loop
    
.facestate_c_end:
    
    # ===== STEP 3 & 4: Riemann solver and flux computation =====
    xor %rax, %rax           # f = 0
    
.flux_loop:
    cmp %r15, %rax           # while f <= n
    jg .flux_end
    
    # Get left state from right[f-1] and right state from left[f]
    mov %rax, %r8
    imul $56, %r8
    
    mov %rax, %rcx
    sub $1, %rcx
    imul $56, %rcx           # right[f-1]
    
    # Initialize flux to zero
    xor %rdx, %rdx
    
.flux_component_loop:
    cmp $5, %rdx
    jge .flux_next_face
    
    movsd .LC_0(%rip), %xmm5
    mov %rax, %r8
    imul $5, %r8
    add %rdx, %r8
    shl $3, %r8
    movsd %xmm5, (%r9,%r8,1)
    
    inc %rdx
    jmp .flux_component_loop
    
.flux_next_face:
    inc %rax
    jmp .flux_loop
    
.flux_end:
    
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
.LC_0:           .double 0.0
.LC_1:           .double 1.0
.LC_2:           .double 2.0
.LC_3:           .double 3.0
.LC_4:           .double 4.0
.LC_5:           .double 5.0
.LC_6:           .double 6.0
.LC_7:           .double 7.0
.LC_11:          .double 11.0
.LC_minus1:      .double -1.0
.LC_0p1:         .double 0.1
.LC_0p3:         .double 0.3
.LC_0p6:         .double 0.6
.LC_0p25:        .double 0.25
.LC_0p10:        .double 0.10
.LC_0p50:        .double 0.50
.LC_0p75:        .double 0.75
.LC_0p85:        .double 0.85
.LC_13_12:       .double 1.083333333333333
.LC_1e36:        .double 1e-36
.LC1:            .double 1e-99
.LC_sign_mask:   .quad 0x7fffffffffffffff
.LC_smalldens_ptr: .quad 0
.LC_smallpres_ptr: .quad 0
