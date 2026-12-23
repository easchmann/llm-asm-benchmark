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
    
    mov %rdi, %r12            # n
    mov %rsi, %r13            # q
    mov %rdx, %r14            # shock
    mov %rcx, %rbx            # hybrid
    mov %r8, %r15             # flux
    
    # Allocate space on stack
    mov %r12, %rax
    add $2, %rax              # n+2
    mov %rax, %r10            # save n+2
    imul $56, %rax            # (n+2)*7*8
    
    mov %rax, %rcx
    add $56, %rcx             # flat array size
    add %rcx, %rax
    add %rcx, %rax            # total: (n+2)*56 + (n+2)*56 + (n+2)*56
    
    sub %rax, %rsp
    and $-16, %rsp            # align to 16 bytes
    
    mov %rsp, %r8             # flat base
    mov %r8, %r9
    add $56, %r9
    imul %r10, %r9
    mov %r9, %r9              # left base = flat + (n+2)*56
    
    mov %r9, %rax
    mov %r10, %rcx
    imul $56, %rcx
    add %rcx, %rax            # right base
    mov %rax, %r11
    
    # ===== Step 1: Compute flattening coefficients for cells -1 to n =====
    mov $-1, %rcx             # c loop counter
    
.flat_loop:
    cmp %r12, %rcx
    jg .flat_done
    
    # Get p[c-1], p[c], p[c+1], p[c-2], p[c+2]
    mov %rcx, %rax
    add $2, %rax              # c-1+3 = c+2
    imul $56, %rax
    add %r13, %rax
    movsd 32(%rax), %xmm0     # p[c-1]
    
    mov %rcx, %rax
    add $3, %rax              # c+3
    imul $56, %rax
    add %r13, %rax
    movsd 32(%rax), %xmm1     # p[c]
    
    mov %rcx, %rax
    add $4, %rax              # c+1+3 = c+4
    imul $56, %rax
    add %r13, %rax
    movsd 32(%rax), %xmm2     # p[c+1]
    
    mov %rcx, %rax
    add $1, %rax              # c-2+3 = c+1
    imul $56, %rax
    add %r13, %rax
    movsd 32(%rax), %xmm3     # p[c-2]
    
    mov %rcx, %rax
    add $5, %rax              # c+2+3 = c+5
    imul $56, %rax
    add %r13, %rax
    movsd 32(%rax), %xmm4     # p[c+2]
    
    # d1 = |p[c+1] - p[c-1]|
    movsd %xmm2, %xmm5
    subsd %xmm0, %xmm5
    movsd %xmm5, %xmm7
    xorpd %xmm0, %xmm0
    comisd %xmm7, %xmm0
    jbe .d1_positive
    movsd .LCnegmask, %xmm0
    xorpd %xmm0, %xmm5
.d1_positive:
    
    # d2 = |p[c+2] - p[c-2]|
    movsd %xmm4, %xmm6
    subsd %xmm3, %xmm6
    movsd %xmm6, %xmm7
    xorpd %xmm0, %xmm0
    comisd %xmm7, %xmm0
    jbe .d2_positive
    movsd .LCnegmask, %xmm0
    xorpd %xmm0, %xmm6
.d2_positive:
    
    # b = d1 / max(d2, 1e-99)
    movsd .LC1e99, %xmm7
    maxsd %xmm6, %xmm7
    movsd %xmm5, %xmm0
    divsd %xmm7, %xmm0       # b
    
    # z = d1 / (gamma[c] * p[c])
    mov %rcx, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 40(%rax), %xmm6    # gamma[c]
    movsd 32(%rax), %xmm7    # p[c]
    mulsd %xmm7, %xmm6       # gamma[c]*p[c]
    movsd %xmm5, %xmm7
    divsd %xmm6, %xmm7       # z
    
    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd .LC085, %xmm6
    subsd %xmm0, %xmm6
    movsd .LC01, %xmm2
    divsd %xmm2, %xmm6
    xorpd %xmm3, %xmm3
    maxsd %xmm3, %xmm6
    movsd .LC1, %xmm3
    minsd %xmm3, %xmm6       # a
    
    # g = 1, then check if u[c+1] < u[c]
    movsd .LC1, %xmm2
    
    mov %rcx, %rax
    add $4, %rax              # c+1+3
    imul $56, %rax
    add %r13, %rax
    movsd 8(%rax), %xmm3     # u[c+1]
    
    mov %rcx, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    movsd 8(%rax), %xmm4     # u[c]
    
    comisd %xmm4, %xmm3
    jae .skip_g_update
    
    # g = max(a, min(1, (0.75 - z) / 0.50))
    movsd .LC075, %xmm3
    subsd %xmm7, %xmm3
    movsd .LC05, %xmm4
    divsd %xmm4, %xmm3
    movsd .LC1, %xmm4
    minsd %xmm4, %xmm3
    maxsd %xmm6, %xmm3
    movsd %xmm3, %xmm2       # g
    
.skip_g_update:
    # flat[c] = min(1, g)
    movsd .LC1, %xmm3
    minsd %xmm2, %xmm3
    
    mov %rcx, %rax
    add $1, %rax
    imul $8, %rax
    movsd %xmm3, (%r8, %rax)
    
    inc %rcx
    jmp .flat_loop
    
.flat_done:
    # ===== Step 2: Reconstruction for faces -1 to n =====
    mov $-1, %rcx             # c loop counter
    
.recon_loop:
    cmp %r12, %rcx
    jg .recon_done
    
    xor %r11, %r11            # k = 0..6
    
.recon_var_loop:
    cmp $7, %r11
    jge .recon_next_cell
    
    # Get s0, s1, s2, s3, s4 for variable k
    mov %rcx, %rax
    add $1, %rax              # c-2+3 = c+1
    imul $56, %rax
    add %r13, %rax
    add %r11, %rax
    movsd (%rax), %xmm0       # s0
    
    mov %rcx, %rax
    add $2, %rax              # c-1+3 = c+2
    imul $56, %rax
    add %r13, %rax
    add %r11, %rax
    movsd (%rax), %xmm1       # s1
    
    mov %rcx, %rax
    add $3, %rax              # c+3
    imul $56, %rax
    add %r13, %rax
    add %r11, %rax
    movsd (%rax), %xmm2       # s2 (center)
    
    mov %rcx, %rax
    add $4, %rax              # c+1+3 = c+4
    imul $56, %rax
    add %r13, %rax
    add %r11, %rax
    movsd (%rax), %xmm3       # s3
    
    mov %rcx, %rax
    add $5, %rax              # c+2+3 = c+5
    imul $56, %rax
    add %r13, %rax
    add %r11, %rax
    movsd (%rax), %xmm4       # s4
    
    # Save s2 (center value)
    sub $8, %rsp
    movsd %xmm2, (%rsp)       # save s2
    
    # Compute smoothness indicators b1, b2, b3
    # b1 = 13/12*(s0-2*s1+s2)^2 + 0.25*(s0-4*s1+3*s2)^2
    movsd %xmm0, %xmm5
    movsd .LC2, %xmm6
    mulsd %xmm1, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5       # s0-2*s1+s2
    mulsd %xmm5, %xmm5
    movsd .LC13_12, %xmm6
    mulsd %xmm6, %xmm5       # part 1
    
    movsd %xmm0, %xmm6
    movsd .LC4, %xmm7
    mulsd %xmm1, %xmm7
    subsd %xmm7, %xmm6
    movsd .LC3, %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm6       # s0-4*s1+3*s2
    mulsd %xmm6, %xmm6
    movsd .LC025, %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5       # b1
    
    # b2 = 13/12*(s1-2*s2+s3)^2 + 0.25*(s1-s3)^2
    movsd %xmm1, %xmm6
    movsd .LC2, %xmm7
    mulsd %xmm2, %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm3, %xmm6       # s1-2*s2+s3
    mulsd %xmm6, %xmm6
    movsd .LC13_12, %xmm7
    mulsd %xmm7, %xmm6       # part 1
    
    movsd %xmm1, %xmm7
    subsd %xmm3, %xmm7       # s1-s3
    mulsd %xmm7, %xmm7
    movsd .LC025, %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm7, %xmm6       # b2
    
    # b3 = 13/12*(s2-2*s3+s4)^2 + 0.25*(3*s2-4*s3+s4)^2
    movsd %xmm2, %xmm7
    movsd .LC2, %xmm8
    mulsd %xmm3, %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm4, %xmm7       # s2-2*s3+s4
    mulsd %xmm7, %xmm7
    movsd .LC13_12, %xmm8
    mulsd %xmm8, %xmm7       # part 1
    
    movsd .LC3, %xmm8
    mulsd %xmm2, %xmm8
    movsd .LC4, %xmm9
    mulsd %xmm3, %xmm9
    subsd %xmm9, %xmm8
    addsd %xmm4, %xmm8       # 3*s2-4*s3+s4
    mulsd %xmm8, %xmm8
    movsd .LC025, %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm7       # b3
    
    # tau = |b1 - b3|
    movsd %xmm5, %xmm8
    subsd %xmm7, %xmm8
    movsd %xmm8, %xmm9
    xorpd %xmm10, %xmm10
    comisd %xmm9, %xmm10
    jbe .tau_positive
    movsd .LCnegmask, %xmm10
    xorpd %xmm10, %xmm8
.tau_positive:
    
    # c1 = 1 + tau/(b1 + 1e-36)
    movsd .LC1e36, %xmm9
    addsd %xmm5, %xmm9
    movsd %xmm8, %xmm10
    divsd %xmm9, %xmm10
    movsd .LC1, %xmm9
    addsd %xmm10, %xmm9      # c1
    
    # c2 = 1 + tau/(b2 + 1e-36)
    movsd .LC1e36, %xmm10
    addsd %xmm6, %xmm10
    movsd %xmm8, %xmm11
    divsd %xmm10, %xmm11
    movsd .LC1, %xmm10
    addsd %xmm11, %xmm10     # c2
    
    # c3 = 1 + tau/(b3 + 1e-36)
    movsd .LC1e36, %xmm11
    addsd %xmm7, %xmm11
    movsd %xmm8, %xmm12
    divsd %xmm11, %xmm12
    movsd .LC1, %xmm11
    addsd %xmm12, %xmm11     # c3
    
    # Compute R1 = (2*s0 - 7*s1 + 11*s2)/6
    movsd .LC2, %xmm12
    mulsd %xmm0, %xmm12
    movsd .LC7, %xmm13
    mulsd %xmm1, %xmm13
    subsd %xmm13, %xmm12
    movsd .LC11, %xmm13
    mulsd %xmm2, %xmm13
    addsd %xmm13, %xmm12
    movsd .LC6inv, %xmm13
    mulsd %xmm13, %xmm12     # R1
    
    # Compute R2 = (-s1 + 5*s2 + 2*s3)/6
    movsd .LCm1, %xmm13
    mulsd %xmm1, %xmm13
    movsd .LC5, %xmm14
    mulsd %xmm2, %xmm14
    addsd %xmm14, %xmm13
    movsd .LC2, %xmm14
    mulsd %xmm3, %xmm14
    addsd %xmm14, %xmm13
    movsd .LC6inv, %xmm14
    mulsd %xmm14, %xmm13     # R2
    
    # Compute R3 = (2*s2 + 5*s3 - s4)/6
    movsd .LC2, %xmm14
    mulsd %xmm2, %xmm14
    movsd .LC5, %xmm15
    mulsd %xmm3, %xmm15
    addsd %xmm15, %xmm14
    movsd .LCm1, %xmm15
    mulsd %xmm4, %xmm15
    addsd %xmm15, %xmm14
    movsd .LC6inv, %xmm15
    mulsd %xmm15, %xmm14     # R3
    
    # Right weights: w1=0.1*c1, w2=0.6*c2, w3=0.3*c3
    movsd .LC01, %xmm0
    mulsd %xmm9, %xmm0       # w1
    movsd .LC06, %xmm1
    mulsd %xmm10, %xmm1      # w2
    movsd .LC03, %xmm3
    mulsd %xmm11, %xmm3      # w3
    
    movsd %xmm0, %xmm4
    addsd %xmm1, %xmm4
    addsd %xmm3, %xmm4       # sum
    
    divsd %xmm4, %xmm0
    divsd %xmm4, %xmm1
    divsd %xmm4, %xmm3
    
    movsd %xmm0, %xmm4
    mulsd %xmm12, %xmm4      # w1*R1
    movsd %xmm1, %xmm5
    mulsd %xmm13, %xmm5      # w2*R2
    addsd %xmm5, %xmm4
    movsd %xmm3, %xmm5
    mulsd %xmm14, %xmm5      # w3*R3
    addsd %xmm5, %xmm4       # r_right
    
    # Compute L1 = (-s0 + 5*s1 + 2*s2)/6
    movsd .LCm1, %xmm5
    mulsd %xmm0, %xmm5
    movsd .LC5, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm6, %xmm5
    movsd .LC2, %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd .LC6inv, %xmm6
    mulsd %xmm6, %xmm5       # L1
    
    # Compute L2 = (2*s1 + 5*s2 - s3)/6
    movsd .LC2, %xmm6
    mulsd %xmm1, %xmm6
    movsd .LC5, %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm6
    movsd .LCm1, %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm7, %xmm6
    movsd .LC6inv, %xmm7
    mulsd %xmm7, %xmm6       # L2
    
    # Compute L3 = (11*s2 - 7*s3 + 2*s4)/6
    movsd .LC11, %xmm7
    mulsd %xmm2, %xmm7
    movsd .LC7, %xmm8
    mulsd %xmm3, %xmm8
    subsd %xmm8, %xmm7
    movsd .LC2, %xmm8
    mulsd %xmm4, %xmm8
    addsd %xmm8, %xmm7
    movsd .LC6inv, %xmm8
    mulsd %xmm8, %xmm7       # L3
    
    # Left weights: w1=0.3*c1, w2=0.6*c2, w3=0.1*c3
    movsd .LC03, %xmm8
    mulsd %xmm9, %xmm8       # w1
    movsd .LC06, %xmm9
    mulsd %xmm10, %xmm9      # w2
    movsd .LC01, %xmm10
    mulsd %xmm11, %xmm10     # w3
    
    movsd %xmm8, %xmm11
    addsd %xmm9, %xmm11
    addsd %xmm10, %xmm11     # sum
    
    divsd %xmm11, %xmm8
    divsd %xmm11, %xmm9
    divsd %xmm11, %xmm10
    
    movsd %xmm8, %xmm11
    mulsd %xmm5, %xmm11      # w1*L1
    movsd %xmm9, %xmm12
    mulsd %xmm6, %xmm12      # w2*L2
    addsd %xmm12, %xmm11
    movsd %xmm10, %xmm12
    mulsd %xmm7, %xmm12      # w3*L3
    addsd %xmm12, %xmm11     # r_left
    
    # Load flattening coefficient flat[c]
    mov %rcx, %rax
    add $1, %rax
    imul $8, %rax
    movsd (%r8, %rax), %xmm12  # flat[c]
    
    # Load s2 from stack
    movsd (%rsp), %xmm2
    add $8, %rsp
    
    # Apply flattening: l = flat[c]*l + (1-flat[c])*s2
    movsd .LC1, %xmm13
    subsd %xmm12, %xmm13     # 1-flat[c]
    
    movsd %xmm12, %xmm14
    mulsd %xmm11, %xmm14     # flat[c]*l
    movsd %xmm13, %xmm15
    mulsd %xmm2, %xmm15      # (1-flat[c])*s2
    addsd %xmm15, %xmm14     # l_flat
    
    movsd %xmm12, %xmm15
    mulsd %xmm4, %xmm15      # flat[c]*r
    movsd %xmm13, %xmm0
    mulsd %xmm2, %xmm0       # (1-flat[c])*s2
    addsd %xmm0, %xmm15      # r_flat
    
    # Check monotonicity: if (r - s2)*(s2 - l) <= 0: l = s2, r = s2
    movsd %xmm15, %xmm0
    subsd %xmm2, %xmm0       # r - s2
    movsd %xmm2, %xmm1
    subsd %xmm14, %xmm1      # s2 - l
    mulsd %xmm1, %xmm0       # (r-s2)*(s2-l)
    
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .mono_ok
    movsd %xmm2, %xmm14
    movsd %xmm2, %xmm15
.mono_ok:
    
    # Store left[c][k] and right[c][k]
    mov %rcx, %rax
    add $1, %rax
    imul $56, %rax
    
    movsd %xmm14, (%r9, %rax)   # left[c][k]
    movsd %xmm15, (%r11, %rax)  # right[c][k]
    
    inc %r11
    jmp .recon_var_loop
    
.recon_next_cell:
    inc %rcx
    jmp .recon_loop
    
.recon_done:
    # ===== Apply density and pressure floors =====
    mov $-1, %rcx
    
.floor_loop:
    cmp %r12, %rcx
    jg .floor_done
    
    mov %rcx, %rax
    add $1, %rax
    imul $56, %rax
    
    # Get smalldens, smallpres from arguments
    movsd -16(%rbp), %xmm0   # smalldens
    movsd -24(%rbp), %xmm1   # smallpres
    
    # Floor density in left
    movsd (%r9, %rax), %xmm2
    maxsd %xmm0, %xmm2
    movsd %xmm2, (%r9, %rax)
    
    # Floor density in right
    movsd (%r11, %rax), %xmm2
    maxsd %xmm0, %xmm2
    movsd %xmm2, (%r11, %rax)
    
    # Floor pressure in left
    movsd 32(%r9, %rax), %xmm2
    maxsd %xmm1, %xmm2
    movsd %xmm2, 32(%r9, %rax)
    
    # Floor pressure in right
    movsd 32(%r11, %rax), %xmm2
    maxsd %xmm1, %xmm2
    movsd %xmm2, 32(%r11, %rax)
    
    inc %rcx
    jmp .floor_loop
    
.floor_done:
    # ===== Step 3: Riemann solver for faces =====
    xor %rcx, %rcx           # f = 0
    
.face_loop:
    cmp %r12, %rcx
    jg .face_done
    
    # Get left state: right[f-1]
    mov %rcx, %rax
    sub $1, %rax
    add $1, %rax             # f-1+1 = f, but we want f-1+1 = f in left/right arrays (offset by 1)
    imul $56, %rax
    
    movsd (%r11, %rax), %xmm0      # rho_L
    movsd 8(%r11, %rax), %xmm1     # u_L
    movsd 16(%r11, %rax), %xmm2    # v_L
    movsd 24(%r11, %rax), %xmm3    # w_L
    movsd 32(%r11, %rax), %xmm4    # p_L
    movsd 40(%r11, %rax), %xmm5    # gamma_L
    movsd 48(%r11, %rax), %xmm6    # re_L
    
    # Get right state: left[f]
    mov %rcx, %rax
    add $1, %rax
    imul $56, %rax
    
    movsd (%r9, %rax), %xmm7       # rho_R
    movsd 8(%r9, %rax), %xmm8      # u_R
    movsd 16(%r9, %rax), %xmm9     # v_R
    movsd 24(%r9, %rax), %xmm10    # w_R
    movsd 32(%r9, %rax), %xmm11    # p_R
    movsd 40(%r9, %rax), %xmm12    # gamma_R
    movsd 48(%r9, %rax), %xmm13    # re_R
    
    # Check for tiny values
    movsd -8(%rbp), %xmm14  # tiny
    movsd %xmm0, %xmm15
    minsd %xmm7, %xmm15
    minsd %xmm4, %xmm15
    minsd %xmm11, %xmm15
    comisd %xmm14, %xmm15
    jb .tiny_flux_face
    
    # Save all state values
    sub $160, %rsp           # space for states and intermediates
    movsd %xmm0, (%rsp)      # rho_L
    movsd %xmm1, 8(%rsp)     # u_L
    movsd %xmm2, 16(%rsp)    # v_L
    movsd %xmm3, 24(%rsp)    # w_L
    movsd %xmm4, 32(%rsp)    # p_L
    movsd %xmm5, 40(%rsp)    # gamma_L
    movsd %xmm6, 48(%rsp)    # re_L
    movsd %xmm7, 56(%rsp)    # rho_R
    movsd %xmm8, 64(%rsp)    # u_R
    movsd %xmm9, 72(%rsp)    # v_R
    movsd %xmm10, 80(%rsp)   # w_R
    movsd %xmm11, 88(%rsp)   # p_R
    movsd %xmm12, 96(%rsp)   # gamma_R
    movsd %xmm13, 104(%rsp)  # re_R
    
    # Compute sound speeds c_L and c_R
    # c_L = sqrt(gamma_L * p_L / rho_L)
    movsd 40(%rsp), %xmm14
    mulsd 32(%rsp), %xmm14
    divsd (%rsp), %xmm14
    sqrtsd %xmm14, %xmm14    # c_L
    movsd %xmm14, 112(%rsp)
    
    # c_R = sqrt(gamma_R * p_R / rho_R)
    movsd 96(%rsp), %xmm15
    mulsd 88(%rsp), %xmm15
    divsd 56(%rsp), %xmm15
    sqrtsd %xmm15, %xmm15    # c_R
    movsd %xmm15, 120(%rsp)
    
    # Wave speeds
    # SL = min(u_L - c_L, u_R - c_R)
    movsd 8(%rsp), %xmm0
    subsd %xmm14, %xmm0
    movsd 64(%rsp), %xmm1
    subsd %xmm15, %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, 128(%rsp)    # SL
    
    # SR = max(u_L + c_L, u_R + c_R)
    movsd 8(%rsp), %xmm0
    addsd %xmm14, %xmm0
    movsd 64(%rsp), %xmm1
    addsd %xmm15, %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 136(%rsp)    # SR
    
    # Compute conservative variables
    # U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L)
    movsd (%rsp), %xmm0       # rho_L
    movsd 8(%rsp), %xmm1      # u_L
    movsd 16(%rsp), %xmm2     # v_L
    movsd 24(%rsp), %xmm3     # w_L
    movsd 48(%rsp), %xmm4     # re_L
    
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5        # rho_L*u_L
    
    movsd %xmm0, %xmm6
    mulsd %xmm2, %xmm6        # rho_L*v_L
    
    movsd %xmm0, %xmm7
    mulsd %xmm3, %xmm7        # rho_L*w_L
    
    # E_L = 0.5*rho_L*(u_L^2 + v_L^2 + w_L^2) + re_L
    movsd %xmm1, %xmm8
    mulsd %xmm8, %xmm8        # u_L^2
    movsd %xmm2, %xmm9
    mulsd %xmm9, %xmm9        # v_L^2
    addsd %xmm9, %xmm8
    movsd %xmm3, %xmm9
    mulsd %xmm9, %xmm9        # w_L^2
    addsd %xmm9, %xmm8
    mulsd %xmm0, %xmm8        # rho_L*(u_L^2+v_L^2+w_L^2)
    mulsd .LChalf, %xmm8
    addsd %xmm4, %xmm8        # E_L
    
    movsd %xmm0, 40(%rsp)     # U_L[0] = rho_L
    movsd %xmm5, 42(%rsp)     # U_L[1] = rho_L*u_L
    movsd %xmm6, 44(%rsp)     # U_L[2] = rho_L*v_L
    movsd %xmm7, 46(%rsp)     # U_L[3] = rho_L*w_L
    movsd %xmm8, 48(%rsp)     # U_L[4] = E_L
    
    # U_R = (rho_R, rho_R*u_R, rho_R*v_R, rho_R*w_R, E_R)
    movsd 56(%rsp), %xmm0     # rho_R
    movsd 64(%rsp), %xmm1     # u_R
    movsd 72(%rsp), %xmm2     # v_R
    movsd 80(%rsp), %xmm3     # w_R
    movsd 104(%rsp), %xmm4    # re_R
    
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5        # rho_R*u_R
    
    movsd %xmm0, %xmm6
    mulsd %xmm2, %xmm6        # rho_R*v_R
    
    movsd %xmm0, %xmm7
    mulsd %xmm3, %xmm7        # rho_R*w_R
    
    # E_R = 0.5*rho_R*(u_R^2 + v_R^2 + w_R^2) + re_R
    movsd %xmm1, %xmm8
    mulsd %xmm8, %xmm8        # u_R^2
    movsd %xmm2, %xmm9
    mulsd %xmm9, %xmm9        # v_R^2
    addsd %xmm9, %xmm8
    movsd %xmm3, %xmm9
    mulsd %xmm9, %xmm9        # w_R^2
    addsd %xmm9, %xmm8
    mulsd %xmm0, %xmm8        # rho_R*(u_R^2+v_R^2+w_R^2)
    mulsd .LChalf, %xmm8
    addsd %xmm4, %xmm8        # E_R
    
    movsd %xmm0, 56(%rsp)     # U_R[0] = rho_R
    movsd %xmm5, 58(%rsp)     # U_R[1] = rho_R*u_R
    movsd %xmm6, 60(%rsp)     # U_R[2] = rho_R*v_R
    movsd %xmm7, 62(%rsp)     # U_R[3] = rho_R*w_R
    movsd %xmm8, 64(%rsp)     # U_R[4] = E_R
    
    # Compute F_L and F_R
    # F_K = (rho_K*u_K, rho_K*u_K^2 + p_K, rho_K*u_K*v_K, rho_K*u_K*w_K, (E_K + p_K)*u_K)
    
    # F_L
    movsd 42(%rsp), %xmm0     # rho_L*u_L
    movsd (%rsp), %xmm1       # rho_L
    movsd 8(%rsp), %xmm2      # u_L
    movsd 32(%rsp), %xmm3     # p_L
    
    movsd %xmm0, %xmm4        # mass flux
    movsd %xmm0, %xmm5
    mulsd %xmm2, %xmm5
    addsd %xmm3, %xmm5        # x-mom flux (rho*u^2 + p)
    
    movsd 44(%rsp), %xmm6
    mulsd %xmm2, %xmm6        # rho*v*u
    
    movsd 46(%rsp), %xmm7
    mulsd %xmm2, %xmm7        # rho*w*u
    
    movsd 48(%rsp), %xmm8     # E_L
    addsd %xmm3, %xmm8        # E_L + p_L
    mulsd %xmm2, %xmm8        # (E_L + p_L)*u_L
    
    movsd %xmm4, 70(%rsp)     # F_L[0]
    movsd %xmm5, 72(%rsp)     # F_L[1]
    movsd %xmm6, 74(%rsp)     # F_L[2]
    movsd %xmm7, 76(%rsp)     # F_L[3]
    movsd %xmm8, 78(%rsp)     # F_L[4]
    
    # F_R
    movsd 58(%rsp), %xmm0     # rho_R*u_R
    movsd 56(%rsp), %xmm1     # rho_R
    movsd 64(%rsp), %xmm2     # u_R
    movsd 88(%rsp), %xmm3     # p_R
    
    movsd %xmm0, %xmm4        # mass flux
    movsd %xmm0, %xmm5
    mulsd %xmm2, %xmm5
    addsd %xmm3, %xmm5        # x-mom flux
    
    movsd 60(%rsp), %xmm6
    mulsd %xmm2, %xmm6        # rho*v*u
    
    movsd 62(%rsp), %xmm7
    mulsd %xmm2, %xmm7        # rho*w*u
    
    movsd 64(%rsp), %xmm8     # E_R
    addsd %xmm3, %xmm8        # E_R + p_R
    mulsd %xmm2, %xmm8        # (E_R + p_R)*u_R
    
    movsd %xmm4, 80(%rsp)     # F_R[0]
    movsd %xmm5, 82(%rsp)     # F_R[1]
    movsd %xmm6, 84(%rsp)     # F_R[2]
    movsd %xmm7, 86(%rsp)     # F_R[3]
    movsd %xmm8, 88(%rsp)     # F_R[4]
    
    # Check shock and apply Riemann solver
    cmp $0, %rbx              # hybrid != 0?
    je .no_hybrid
    
    # Check shock[f-1] and shock[f]
    mov %rcx, %rax
    sub $1, %rax
    cmp $0, (%r14, %rax, 8)
    jne .apply_hybrid
    
    mov %rcx, %rax
    cmp $0, (%r14, %rax, 8)
    je .no_hybrid
    
.apply_hybrid:
    # Use hybrid Riemann: F = HLL flux with full wave structure
    movsd 128(%rsp), %xmm0    # SL
    movsd 136(%rsp), %xmm1    # SR
    
    xorpd %xmm2, %xmm2
    comisd %xmm0, %xmm2
    jb .hll_left_state
    
    # SL >= 0: use F_L
    movsd 70(%rsp), %xmm3
    movsd 72(%rsp), %xmm4
    movsd 74(%rsp), %xmm5
    movsd 76(%rsp), %xmm6
    movsd 78(%rsp), %xmm7
    jmp .store_flux
    
.hll_left_state:
    comisd %xmm1, %xmm2
    jae .hll_middle_state
    
    # SR < 0: use F_R
    movsd 80(%rsp), %xmm3
    movsd 82(%rsp), %xmm4
    movsd 84(%rsp), %xmm5
    movsd 86(%rsp), %xmm6
    movsd 88(%rsp), %xmm7
    jmp .store_flux
    
.hll_middle_state:
    # HLL: F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)
    movsd 128(%rsp), %xmm0    # SL
    movsd 136(%rsp), %xmm1    # SR
    
    # Compute U_R - U_L
    movsd 56(%rsp), %xmm2     # rho_R
    subsd (%rsp), %xmm2       # rho_R - rho_L
    
    movsd 58(%rsp), %xmm3     # rho_R*u_R
    subsd 42(%rsp), %xmm3     # rho_R*u_R - rho_L*u_L
    
    movsd 60(%rsp), %xmm4     # rho_R*v_R
    subsd 44(%rsp), %xmm4     # rho_R*v_R - rho_L*v_L
    
    movsd 62(%rsp), %xmm5     # rho_R*w_R
    subsd 46(%rsp), %xmm5     # rho_R*w_R - rho_L*w_L
    
    movsd 64(%rsp), %xmm6     # E_R
    subsd 48(%rsp), %xmm6     # E_R - E_L
    
    # SR*F_L - SL*F_R
    movsd 70(%rsp), %xmm7     # F_L[0]
    mulsd %xmm1, %xmm7        # SR*F_L[0]
    movsd 80(%rsp), %xmm8     # F_R[0]
    mulsd %xmm0, %xmm8        # SL*F_R[0]
    subsd %xmm8, %xmm7        # SR*F_L[0] - SL*F_R[0]
    
    # + SR*SL*(U_R - U_L)
    movsd %xmm0, %xmm8
    mulsd %xmm1, %xmm8        # SR*SL
    movsd %xmm8, %xmm9
    mulsd %xmm2, %xmm9        # SR*SL*(rho_R - rho_L)
    addsd %xmm9, %xmm7
    
    # Divide by SR - SL
    movsd %xmm1, %xmm9
    subsd %xmm0, %xmm9        # SR - SL
    divsd %xmm9, %xmm7
    
    movsd 72(%rsp), %xmm10    # F_L[1]
    mulsd %xmm1, %xmm10
    movsd 82(%rsp), %xmm11    # F_R[1]
    mulsd %xmm0, %xmm11
    subsd %xmm11, %xmm10
    movsd %xmm8, %xmm11
    mulsd %xmm3, %xmm11
    addsd %xmm11, %xmm10
    divsd %xmm9, %xmm10
    
    movsd 74(%rsp), %xmm11    # F_L[2]
    mulsd %xmm1, %xmm11
    movsd 84(%rsp), %xmm12    # F_R[2]
    mulsd %xmm0, %xmm12
    subsd %xmm12, %xmm11
    movsd %xmm8, %xmm12
    mulsd %xmm4, %xmm12
    addsd %xmm12, %xmm11
    divsd %xmm9, %xmm11
    
    movsd 76(%rsp), %xmm12    # F_L[3]
    mulsd %xmm1, %xmm12
    movsd 86(%rsp), %xmm13    # F_R[3]
    mulsd %xmm0, %xmm13
    subsd %xmm13, %xmm12
    movsd %xmm8, %xmm13
    mulsd %xmm5, %xmm13
    addsd %xmm13, %xmm12
    divsd %xmm9, %xmm12
    
    movsd 78(%rsp), %xmm13    # F_L[4]
    mulsd %xmm1, %xmm13
    movsd 88(%rsp), %xmm14    # F_R[4]
    mulsd %xmm0, %xmm14
    subsd %xmm14, %xmm13
    movsd %xmm8, %xmm14
    mulsd %xmm6, %xmm14
    addsd %xmm14, %xmm13
    divsd %xmm9, %xmm13
    
    movsd %xmm7, %xmm3
    movsd %xmm10, %xmm4
    movsd %xmm11, %xmm5
    movsd %xmm12, %xmm6
    movsd %xmm13, %xmm7
    jmp .store_flux
    
.no_hybrid:
    # Standard Roe/HLL Riemann solver
    movsd 128(%rsp), %xmm0    # SL
    movsd 136(%rsp), %xmm1    # SR
    
    xorpd %xmm2, %xmm2
    comisd %xmm0, %xmm2
    jae .hll_roe_right
    
    # SL >= 0: F = F_L
    movsd 70(%rsp), %xmm3
    movsd 72(%rsp), %xmm4
    movsd 74(%rsp), %xmm5
    movsd 76(%rsp), %xmm6
    movsd 78(%rsp), %xmm7
    jmp .store_flux
    
.hll_roe_right:
    comisd %xmm1, %xmm2
    jb .hll_roe_middle
    
    # SR < 0: F = F_R
    movsd 80(%rsp), %xmm3
    movsd 82(%rsp), %xmm4
    movsd 84(%rsp), %xmm5
    movsd 86(%rsp), %xmm6
    movsd 88(%rsp), %xmm7
    jmp .store_flux
    
.hll_roe_middle:
    # Use contact discontinuity resolution
    movsd 128(%rsp), %xmm0    # SL
    movsd 136(%rsp), %xmm1    # SR
    
    movsd (%rsp), %xmm2       # rho_L
    movsd 8(%rsp), %xmm3      # u_L
    movsd 56(%rsp), %xmm4     # rho_R
    movsd 64(%rsp), %xmm5     # u_R
    
    # lm = rho_L*(SL - u_L)
    movsd %xmm0, %xmm6
    subsd %xmm3, %xmm6
    mulsd %xmm2, %xmm6        # lm
    
    # rm = rho_R*(SR - u_R)
    movsd %xmm1, %xmm7
    subsd %xmm5, %xmm7
    mulsd %xmm4, %xmm7        # rm
    
    # qs = (rm*u_R - lm*u_L + p_L - p_R) / (rm - lm)
    movsd %xmm7, %xmm8
    mulsd %xmm5, %xmm8        # rm*u_R
    
    movsd %xmm6, %xmm9
    mulsd %xmm3, %xmm9        # lm*u_L
    subsd %xmm9, %xmm8
    
    movsd 32(%rsp), %xmm9     # p_L
    addsd %xmm9, %xmm8
    
    movsd 88(%rsp), %xmm9     # p_R
    subsd %xmm9, %xmm8        # numerator
    
    movsd %xmm7, %xmm9
    subsd %xmm6, %xmm9        # rm - lm
    divsd %xmm9, %xmm8        # qs
    
    movsd %xmm8, 144(%rsp)    # save qs
    
    # ps = lm*(qs - u_L) + p_L
    movsd %xmm8, %xmm10
    subsd %xmm3, %xmm10       # qs - u_L
    movsd %xmm6, %xmm11
    mulsd %xmm10, %xmm11      # lm*(qs - u_L)
    movsd 32(%rsp), %xmm10
    addsd %xmm10, %xmm11      # ps
    
    movsd %xmm11, 152(%rsp)   # save ps
    
    # Determine which side to use
    xorpd %xmm10, %xmm10
    comisd %xmm8, %xmm10
    jae .qs_negative
    
    # qs >= 0: use L side (K = L, S = SL)
    movsd (%rsp), %xmm10      # rho_L
    movsd 8(%rsp), %xmm11     # u_L
    movsd 40(%rsp), %xmm12    # gamma_L
    movsd 32(%rsp), %xmm13    # p_L
    movsd 48(%rsp), %xmm14    # E_L
    movsd %xmm0, %xmm15       # SL
    jmp .compute_star_state
    
.qs_negative:
    # qs < 0: use R side (K = R, S = SR)
    movsd 56(%rsp), %xmm10    # rho_R
    movsd 64(%rsp), %xmm11    # u_R
    movsd 96(%rsp), %xmm12    # gamma_R
    movsd 88(%rsp), %xmm13    # p_R
    movsd 64(%rsp), %xmm14    # E_R
    movsd %xmm1, %xmm15       # SR
    
.compute_star_state:
    # nk = S - u_K
    movsd %xmm15, %xmm0
    subsd %xmm11, %xmm0       # nk
    
    # dk = S - qs
    movsd %xmm15, %xmm1
    subsd 144(%rsp), %xmm1    # dk
    
    # rho_star = rho_K * nk / dk
    movsd %xmm10, %xmm2
    mulsd %xmm0, %xmm2
    divsd %xmm1, %xmm2        # rho_star
    
    # Us[0] = rho_star
    movsd %xmm2, 90(%rsp)
    
    # us_star = qs (already computed)
    # rhou_star = rho_star * qs
    movsd 144(%rsp), %xmm3
    movsd %xmm2, %xmm4
    mulsd %xmm3, %xmm4        # rhou_star
    movsd %xmm4, 91(%rsp)
    
    # Us[2] = U_K[2] * nk / dk = rho_K*v_K * nk/dk
    movsd 44(%rsp), %xmm4     # rho_L*v_L or rho_R*v_R
    movsd %xmm4, %xmm5
    mulsd %xmm0, %xmm5
    divsd %xmm1, %xmm5
    movsd %xmm5, 92(%rsp)
    
    # Us[3] = U_K[3] * nk / dk
    movsd 46(%rsp), %xmm5     # rho_L*w_L or rho_R*w_R
    movsd %xmm5, %xmm6
    mulsd %xmm0, %xmm6
    divsd %xmm1, %xmm6
    movsd %xmm6, 93(%rsp)
    
    # Us[4] = (U_K[4] * nk + ps*qs - p_K*u_K) / dk
    movsd 48(%rsp), %xmm6     # E_K
    mulsd %xmm0, %xmm6        # E_K * nk
    
    movsd 152(%rsp), %xmm7    # ps
    mulsd 144(%rsp), %xmm7    # ps * qs
    addsd %xmm7, %xmm6
    
    movsd 32(%rsp), %xmm7     # p_K
    mulsd %xmm11, %xmm7       # p_K * u_K
    subsd %xmm7, %xmm6
    
    divsd %xmm1, %xmm6
    movsd %xmm6, 94(%rsp)     # Es
    
    # F = F_K + S * (Us - U_K)
    movsd 70(%rsp), %xmm3     # F_L[0]
    movsd 90(%rsp), %xmm4     # Us[0]
    subsd (%rsp), %xmm4       # Us[0] - U_L[0]
    movsd %xmm15, %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm3
    
    movsd 72(%rsp), %xmm4     # F_L[1]
    movsd 91(%rsp), %xmm5     # Us[1]
    subsd 42(%rsp), %xmm5     # Us[1] - U_L[1]
    movsd %xmm15, %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm4
    
    movsd 74(%rsp), %xmm5     # F_L[2]
    movsd 92(%rsp), %xmm6     # Us[2]
    subsd 44(%rsp), %xmm6
    movsd %xmm15, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm5
    
    movsd 76(%rsp), %xmm6     # F_L[3]
    movsd 93(%rsp), %xmm7     # Us[3]
    subsd 46(%rsp), %xmm7
    movsd %xmm15, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm6
    
    movsd 78(%rsp), %xmm7     # F_L[4]
    movsd 94(%rsp), %xmm8     # Es
    subsd 48(%rsp), %xmm8
    movsd %xmm15, %xmm9
    mulsd %xmm8, %xmm9
    addsd %xmm9, %xmm7
    
.store_flux:
    # Store flux at face f
    mov %rcx, %rax
    imul $40, %rax
    add %r15, %rax
    
    movsd %xmm3, (%rax)
    movsd %xmm4, 8(%rax)
    movsd %xmm5, 16(%rax)
    movsd %xmm6, 24(%rax)
    movsd %xmm7, 32(%rax)
    
    # Add artificial viscosity if cvisc != 0
    movsd -32(%rbp), %xmm0    # cvisc
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .no_visc
    
    # Get cell values for A (f-1) and B (f)
    mov %rcx, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    
    movsd (%rax), %xmm1       # rho_A
    movsd 8(%rax), %xmm2      # u_A
    movsd 16(%rax), %xmm3     # v_A
    movsd 24(%rax), %xmm4     # w_A
    movsd 48(%rax), %xmm5     # re_A
    
    # Save to stack
    sub $80, %rsp
    movsd %xmm1, (%rsp)
    movsd %xmm2, 8(%rsp)
    movsd %xmm3, 16(%rsp)
    movsd %xmm4, 24(%rsp)
    movsd %xmm5, 32(%rsp)
    
    # Get B (cell f)
    mov %rcx, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax
    
    movsd (%rax), %xmm1       # rho_B
    movsd 8(%rax), %xmm2      # u_B
    movsd 16(%rax), %xmm3     # v_B
    movsd 24(%rax), %xmm4     # w_B
    movsd 48(%rax), %xmm5     # re_B
    
    movsd %xmm1, 40(%rsp)
    movsd %xmm2, 48(%rsp)
    movsd %xmm3, 56(%rsp)
    movsd %xmm4, 64(%rsp)
    movsd %xmm5, 72(%rsp)
    
    # nu = cvisc * max(u_A - u_B, 0)
    movsd 8(%rsp), %xmm6
    subsd 48(%rsp), %xmm6     # u_A - u_B
    xorpd %xmm7, %xmm7
    maxsd %xmm7, %xmm6        # max(..., 0)
    movsd -32(%rbp), %xmm7
    mulsd %xmm7, %xmm6        # nu
    
    # Compute C_A = (rho_A, rho_A*u_A, rho_A*v_A, rho_A*w_A, KE_A + re_A)
    movsd (%rsp), %xmm1
    movsd 8(%rsp), %xmm2
    movsd 16(%rsp), %xmm3
    movsd 24(%rsp), %xmm4
    movsd 32(%rsp), %xmm5
    
    movsd %xmm1, %xmm7
    mulsd %xmm2, %xmm7        # rho_A*u_A
    
    movsd %xmm1, %xmm8
    mulsd %xmm3, %xmm8        # rho_A*v_A
    
    movsd %xmm1, %xmm9
    mulsd %xmm4, %xmm9        # rho_A*w_A
    
    # KE_A = 0.5*rho_A*(u_A^2+v_A^2+w_A^2)
    movsd %xmm2, %xmm10
    mulsd %xmm10, %xmm10
    movsd %xmm3, %xmm11
    mulsd %xmm11, %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm4, %xmm11
    mulsd %xmm11, %xmm11
    addsd %xmm11, %xmm10
    mulsd %xmm1, %xmm10
    mulsd .LChalf, %xmm10
    addsd %xmm5, %xmm10       # E_A
    
    # C_A - C_B
    movsd %xmm1, %xmm11
    subsd 40(%rsp), %xmm11    # rho_A - rho_B
    
    movsd %xmm7, %xmm12
    movsd 40(%rsp), %xmm13
    movsd 48(%rsp), %xmm14
    movsd %xmm13, %xmm15
    mulsd %xmm14, %xmm15      # rho_B*u_B
    subsd %xmm15, %xmm12      # (rho*u)_A - (rho*u)_B
    
    movsd %xmm8, %xmm13
    movsd 40(%rsp), %xmm14
    movsd 56(%rsp), %xmm15
    movsd %xmm14, %xmm0
    mulsd %xmm15, %xmm0       # rho_B*v_B
    subsd %xmm0, %xmm13
    
    movsd %xmm9, %xmm14
    movsd 40(%rsp), %xmm15
    movsd 64(%rsp), %xmm0
    movsd %xmm15, %xmm1
    mulsd %xmm0, %xmm1        # rho_B*w_B
    subsd %xmm1, %xmm14
    
    movsd %xmm10, %xmm15
    movsd 40(%rsp), %xmm0
    movsd 48(%rsp), %xmm1
    movsd 56(%rsp), %xmm2
    movsd 64(%rsp), %xmm3
    
    movsd %xmm0, %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    mulsd %xmm0, %xmm4
    mulsd .LChalf, %xmm4
    movsd 72(%rsp), %xmm5
    addsd %xmm5, %xmm4        # E_B
    
    subsd %xmm4, %xmm15       # E_A - E_B
    
    # Multiply by nu
    movsd %xmm11, %xmm0
    mulsd %xmm6, %xmm0
    
    movsd %xmm12, %xmm1
    mulsd %xmm6, %xmm1
    
    movsd %xmm13, %xmm2
    mulsd %xmm6, %xmm2
    
    movsd %xmm14, %xmm3
    mulsd %xmm6, %xmm3
    
    movsd %xmm15, %xmm4
    mulsd %xmm6, %xmm4
    
    # Add to flux
    mov %rcx, %rax
    imul $40, %rax
    add %r15, %rax
    
    movsd (%rax), %xmm5
    addsd %xmm0, %xmm5
    movsd %xmm5, (%rax)
    
    movsd 8(%rax), %xmm5
    addsd %xmm1, %xmm5
    movsd %xmm5, 8(%rax)
    
    movsd 16(%rax), %xmm5
    addsd %xmm2, %xmm5
    movsd %xmm5, 16(%rax)
    
    movsd 24(%rax), %xmm5
    addsd %xmm3, %xmm5
    movsd %xmm5, 24(%rax)
    
    movsd 32(%rax), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, 32(%rax)
    
    add $80, %rsp
    
.no_visc:
    add $160, %rsp
    inc %rcx
    jmp .face_loop
    
.tiny_flux_face:
    xorpd %xmm0, %xmm0
    mov %rcx, %rax
    imul $40, %rax
    add %r15, %rax
    
    movsd %xmm0, (%rax)
    movsd %xmm0, 8(%rax)
    movsd %xmm0, 16(%rax)
    movsd %xmm0, 24(%rax)
    movsd %xmm0, 32(%rax)
    
    add $160, %rsp
    inc %rcx
    jmp .face_loop
    
.face_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.LChalf:     .double 0.5
.LC1:        .double 1.0
.LC01:       .double 0.1
.LC03:       .double 0.3
.LC06:       .double 0.6
.LC025:      .double 0.25
.LC05:       .double 0.5
.LC075:      .double 0.75
.LC085:      .double 0.85
.LC13_12:    .double 1.08333333333333333
.LC1e36:     .double 1e-36
.LC1e99:     .double 1e-99
.LCm1:       .double -1.0
.LC2:        .double 2.0
.LC3:        .double 3.0
.LC4:        .double 4.0
.LC5:        .double 5.0
.LC6inv:     .double 0.16666666666666666
.LC7:        .double 7.0
.LC11:       .double 11.0
.LCnegmask:  .double -0.0
