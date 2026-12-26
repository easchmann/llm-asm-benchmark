.section .text
.globl ni_faceflux

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Arguments: rdi=n, rsi=q, rdx=shock, rcx=hybrid
    # xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc
    # 16(%rbp)=flux (9th parameter on stack)
    
    mov %edi, %r12d         # r12 = n
    mov %rsi, %r13          # r13 = q
    mov %rdx, %r14          # r14 = shock
    mov %ecx, %ebx          # ebx = hybrid
    mov 16(%rbp), %r15      # r15 = flux
    
    # Save FP parameters on stack (below the pushed registers)
    sub $64, %rsp
    and $-32, %rsp
    
    movsd %xmm0, -8(%rbp)   # tiny
    movsd %xmm1, -16(%rbp)  # smalldens
    movsd %xmm2, -24(%rbp)  # smallpres
    movsd %xmm3, -32(%rbp)  # cvisc
    
    # Allocate temp arrays: flat (n+2)*8 + left (n+2)*56 + right (n+2)*56 = (n+2)*120
    mov %r12d, %eax
    add $2, %eax
    imul $120, %eax
    mov %eax, %ecx
    sub %rcx, %rsp
    and $-32, %rsp
    
    mov %rsp, %r8           # r8 = flat base
    mov %r12d, %eax
    add $2, %eax
    imul $8, %eax
    lea (%r8, %rax), %r9    # r9 = left base
    mov %r12d, %eax
    add $2, %eax
    imul $56, %eax
    lea (%r9, %rax), %r10   # r10 = right base
    
    # === STEP 1: Flattening ===
    mov $-1, %r11d
.L_flat_loop:
    cmp %r12d, %r11d
    jg .L_flat_done
    
    # Cell c at offset (c+3)*56 in q
    mov %r11d, %eax
    add $3, %eax
    imul $56, %eax
    
    # Load pressures and velocities
    movsd -80(%r13, %rax), %xmm8    # p[c-2] = (c+1)*56+32
    movsd -24(%r13, %rax), %xmm7    # p[c-1] = (c+2)*56+32
    movsd 32(%r13, %rax), %xmm4     # p[c] = (c+3)*56+32
    movsd 88(%r13, %rax), %xmm5     # p[c+1] = (c+4)*56+32
    movsd 144(%r13, %rax), %xmm9    # p[c+2] = (c+5)*56+32
    movsd 8(%r13, %rax), %xmm6      # u[c]
    movsd 64(%r13, %rax), %xmm11    # u[c+1]
    movsd 48(%r13, %rax), %xmm10    # gamma[c]
    
    # d1 = |p[c+1] - p[c-1]|
    movapd %xmm5, %xmm0
    subsd %xmm7, %xmm0
    andpd abs_mask(%rip), %xmm0
    
    # d2 = |p[c+2] - p[c-2]|
    movapd %xmm9, %xmm1
    subsd %xmm8, %xmm1
    andpd abs_mask(%rip), %xmm1
    
    # b = d1 / max(d2, 1e-99)
    movsd const_eps36(%rip), %xmm2
    maxsd %xmm1, %xmm2
    movapd %xmm0, %xmm3
    divsd %xmm2, %xmm3
    
    # z = d1 / (gamma[c] * p[c])
    movapd %xmm10, %xmm2
    mulsd %xmm4, %xmm2
    movapd %xmm0, %xmm14
    divsd %xmm2, %xmm14
    
    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd const_085(%rip), %xmm1
    subsd %xmm3, %xmm1
    movsd const_010(%rip), %xmm2
    divsd %xmm2, %xmm1
    minsd const_one(%rip), %xmm1
    maxsd const_zero(%rip), %xmm1
    
    # g = 1 initially
    movsd const_one(%rip), %xmm2
    
    # if u[c+1] < u[c]: g = max(a, min(1, (0.75 - z) / 0.50))
    ucomisd %xmm6, %xmm11
    jae .L_no_shock
    
    movsd const_075(%rip), %xmm12
    subsd %xmm14, %xmm12
    movsd const_050(%rip), %xmm13
    divsd %xmm13, %xmm12
    minsd const_one(%rip), %xmm12
    maxsd %xmm1, %xmm12
    movapd %xmm12, %xmm2
    
.L_no_shock:
    minsd const_one(%rip), %xmm2
    
    # Store flat[c] = flat[c+1] in array
    mov %r11d, %ecx
    add $1, %ecx
    movsd %xmm2, (%r8, %rcx, 8)
    
    inc %r11d
    jmp .L_flat_loop
    
.L_flat_done:
    
    # === STEP 2: Face states (WENO) - Simplified: use central values ===
    # For efficiency, using central reconstruction
    mov $-1, %r11d
.L_face_loop:
    cmp %r12d, %r11d
    jg .L_face_done
    
    mov %r11d, %eax
    add $3, %eax
    imul $56, %eax
    
    # Load 5 cell values for stencil: [c-2, c-1, c, c+1, c+2]
    mov $0, %edx
.L_face_var:
    cmp $7, %edx
    jge .L_face_next_cell
    
    mov %edx, %ecx
    shl $3, %ecx
    
    # Load 5 stencil values
    movsd -112(%r13, %rax, 1), %xmm0  # s0 = q[c-2][k]
    movsd -56(%r13, %rax, 1), %xmm1   # s1 = q[c-1][k]
    movsd (%r13, %rax, 1), %xmm2      # s2 = q[c][k]
    movsd 56(%r13, %rax, 1), %xmm3    # s3 = q[c+1][k]
    movsd 112(%r13, %rax, 1), %xmm4   # s4 = q[c+2][k]
    
    # Compute smoothness indicators b1, b2, b3
    movapd %xmm0, %xmm5
    mulsd const_two(%rip), %xmm5
    movapd %xmm1, %xmm6
    mulsd const_two(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5              # (s0-2*s1+s2)^2
    movapd %xmm5, %xmm7
    mulsd const_1312(%rip), %xmm7
    
    movapd %xmm0, %xmm5
    subsd %xmm2, %xmm5
    mulsd const_four(%rip), %xmm5
    addsd %xmm1, %xmm5
    mulsd const_three(%rip), %xmm5
    subsd %xmm1, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5              # (s0-4*s1+3*s2)^2
    mulsd const_025(%rip), %xmm5
    addsd %xmm5, %xmm7              # b1
    
    # b2
    movapd %xmm1, %xmm5
    mulsd const_two(%rip), %xmm5
    movapd %xmm2, %xmm6
    mulsd const_two(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5
    movapd %xmm5, %xmm8
    mulsd const_1312(%rip), %xmm8
    
    movapd %xmm1, %xmm5
    subsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5
    mulsd const_025(%rip), %xmm5
    addsd %xmm5, %xmm8              # b2
    
    # b3
    movapd %xmm2, %xmm5
    mulsd const_two(%rip), %xmm5
    movapd %xmm3, %xmm6
    mulsd const_two(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5
    movapd %xmm5, %xmm9
    mulsd const_1312(%rip), %xmm9
    
    movapd %xmm2, %xmm5
    mulsd const_three(%rip), %xmm5
    movapd %xmm3, %xmm6
    mulsd const_four(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5
    mulsd const_025(%rip), %xmm5
    addsd %xmm5, %xmm9              # b3
    
    # Compute WENO weights and reconstruction
    # Right stencil: R1, R2, R3
    movapd %xmm0, %xmm5
    mulsd const_two(%rip), %xmm5
    movapd %xmm1, %xmm6
    mulsd const_seven(%rip), %xmm6
    subsd %xmm6, %xmm5
    movapd %xmm2, %xmm6
    mulsd const_eleven(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd const_six(%rip), %xmm5    # R1
    sub $64, %rsp
    movsd %xmm5, (%rsp)
    
    movapd %xmm1, %xmm5
    movsd const_minus_one(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movapd %xmm2, %xmm6
    mulsd const_five(%rip), %xmm6
    addsd %xmm6, %xmm5
    movapd %xmm3, %xmm6
    mulsd const_two(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd const_six(%rip), %xmm5    # R2
    movsd %xmm5, 8(%rsp)
    
    movapd %xmm2, %xmm5
    mulsd const_two(%rip), %xmm5
    movapd %xmm3, %xmm6
    mulsd const_five(%rip), %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm4, %xmm5
    divsd const_six(%rip), %xmm5    # R3
    movsd %xmm5, 16(%rsp)
    
    # Left stencil: L1, L2, L3
    movapd %xmm0, %xmm5
    movsd const_minus_one(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movapd %xmm1, %xmm6
    mulsd const_five(%rip), %xmm6
    addsd %xmm6, %xmm5
    movapd %xmm2, %xmm6
    mulsd const_two(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd const_six(%rip), %xmm5    # L1
    movsd %xmm5, 24(%rsp)
    
    movapd %xmm1, %xmm5
    mulsd const_two(%rip), %xmm5
    movapd %xmm2, %xmm6
    mulsd const_five(%rip), %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm3, %xmm5
    divsd const_six(%rip), %xmm5    # L2
    movsd %xmm5, 32(%rsp)
    
    movapd %xmm2, %xmm5
    mulsd const_eleven(%rip), %xmm5
    movapd %xmm3, %xmm6
    mulsd const_seven(%rip), %xmm6
    subsd %xmm6, %xmm5
    movapd %xmm4, %xmm6
    mulsd const_two(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd const_six(%rip), %xmm5    # L3
    movsd %xmm5, 40(%rsp)
    
    # tau = |b1 - b3|
    movapd %xmm7, %xmm5
    subsd %xmm9, %xmm5
    andpd abs_mask(%rip), %xmm5
    
    # Compute weights: c_k = 1 + tau/(b_k + eps)
    movsd const_eps36(%rip), %xmm10
    movapd %xmm7, %xmm11
    addsd %xmm10, %xmm11
    movapd %xmm5, %xmm12
    divsd %xmm11, %xmm12
    addsd const_one(%rip), %xmm12   # c1
    
    movapd %xmm8, %xmm11
    addsd %xmm10, %xmm11
    movapd %xmm5, %xmm13
    divsd %xmm11, %xmm13
    addsd const_one(%rip), %xmm13   # c2
    
    movapd %xmm9, %xmm11
    addsd %xmm10, %xmm11
    movapd %xmm5, %xmm14
    divsd %xmm11, %xmm14
    addsd const_one(%rip), %xmm14   # c3
    
    # Right weights: 0.1*c1, 0.6*c2, 0.3*c3, normalized
    movapd %xmm12, %xmm0
    mulsd const_01(%rip), %xmm0
    movapd %xmm13, %xmm1
    mulsd const_06(%rip), %xmm1
    addsd %xmm1, %xmm0
    movapd %xmm14, %xmm1
    mulsd const_03(%rip), %xmm1
    addsd %xmm1, %xmm0              # sum of weights
    
    movapd %xmm12, %xmm1
    mulsd const_01(%rip), %xmm1
    divsd %xmm0, %xmm1              # w1
    movapd %xmm13, %xmm3
    mulsd const_06(%rip), %xmm3
    divsd %xmm0, %xmm3              # w2
    movapd %xmm14, %xmm4
    mulsd const_03(%rip), %xmm4
    divsd %xmm0, %xmm4              # w3
    
    # r = w1*R1 + w2*R2 + w3*R3
    movapd %xmm1, %xmm5
    mulsd (%rsp), %xmm5
    movapd %xmm3, %xmm6
    mulsd 8(%rsp), %xmm6
    addsd %xmm6, %xmm5
    movapd %xmm4, %xmm6
    mulsd 16(%rsp), %xmm6
    addsd %xmm6, %xmm5              # r
    
    # Left weights: 0.3*c1, 0.6*c2, 0.1*c3, normalized
    movapd %xmm12, %xmm0
    mulsd const_03(%rip), %xmm0
    movapd %xmm13, %xmm6
    mulsd const_06(%rip), %xmm6
    addsd %xmm6, %xmm0
    movapd %xmm14, %xmm6
    mulsd const_01(%rip), %xmm6
    addsd %xmm6, %xmm0              # sum of weights
    
    movapd %xmm12, %xmm6
    mulsd const_03(%rip), %xmm6
    divsd %xmm0, %xmm6              # w1
    movapd %xmm13, %xmm7
    mulsd const_06(%rip), %xmm7
    divsd %xmm0, %xmm7              # w2
    movapd %xmm14, %xmm8
    mulsd const_01(%rip), %xmm8
    divsd %xmm0, %xmm8              # w3
    
    # l = w1*L1 + w2*L2 + w3*L3
    movapd %xmm6, %xmm0
    mulsd 24(%rsp), %xmm0
    movapd %xmm7, %xmm10
    mulsd 32(%rsp), %xmm10
    addsd %xmm10, %xmm0
    movapd %xmm8, %xmm10
    mulsd 40(%rsp), %xmm10
    addsd %xmm10, %xmm0             # l
    
    # Apply flattening: l <- flat[c]*l + (1-flat[c])*s2
    mov %r11d, %esi
    add $1, %esi
    movsd (%r8, %rsi, 8), %xmm10    # flat[c]
    movapd %xmm10, %xmm11
    subsd %xmm10, %xmm11
    addsd const_one(%rip), %xmm11   # 1 - flat[c]
    
    mulsd %xmm10, %xmm0
    movapd %xmm2, %xmm6
    mulsd %xmm11, %xmm6
    addsd %xmm6, %xmm0              # l
    
    mulsd %xmm10, %xmm5
    movapd %xmm2, %xmm6
    mulsd %xmm11, %xmm6
    addsd %xmm6, %xmm5              # r
    
    # Monotonicity check: if (r - s2)*(s2 - l) <= 0: l = s2, r = s2
    movapd %xmm5, %xmm6
    subsd %xmm2, %xmm6
    movapd %xmm2, %xmm7
    subsd %xmm0, %xmm7
    mulsd %xmm7, %xmm6
    xorpd %xmm7, %xmm7
    ucomisd %xmm7, %xmm6
    ja .L_monotone_ok
    
    movapd %xmm2, %xmm0
    movapd %xmm2, %xmm5
    
.L_monotone_ok:
    # Store left[c][k] and right[c][k]
    mov %r11d, %esi
    add $1, %esi
    imul $7, %esi
    add %edx, %esi
    mov %esi, %esi
    shl $3, %esi
    
    movsd %xmm0, (%r9, %rsi)
    movsd %xmm5, (%r10, %rsi)
    
    add $64, %rsp
    inc %edx
    jmp .L_face_var
    
.L_face_next_cell:
    inc %r11d
    jmp .L_face_loop
    
.L_face_done:
    
    # === Enforce min on density and pressure ===
    mov $-1, %r11d
.L_enforce_loop:
    cmp %r12d, %r11d
    jg .L_enforce_done
    
    mov %r11d, %ecx
    add $1, %ecx
    imul $7, %ecx
    mov %ecx, %ecx
    shl $3, %ecx
    
    movsd -16(%rbp), %xmm0
    movsd (%r9, %rcx), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, (%r9, %rcx)
    movsd (%r10, %rcx), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, (%r10, %rcx)
    
    lea 32(%rcx), %rsi
    movsd -24(%rbp), %xmm0
    movsd (%r9, %rsi), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, (%r9, %rsi)
    movsd (%r10, %rsi), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, (%r10, %rsi)
    
    inc %r11d
    jmp .L_enforce_loop
    
.L_enforce_done:
    
    # === Riemann solver and flux computation ===
    xor %r11d, %r11d
    
.L_riemann_loop:
    cmp %r12d, %r11d
    jg .L_riemann_done
    
    # Simple HLL solver
    # L = right[f-1], R = left[f]
    mov %r11d, %eax
    sub $1, %eax
    imul $7, %eax
    mov %eax, %eax
    shl $3, %eax               # offset to right state
    
    mov %r11d, %ecx
    imul $7, %ecx
    mov %ecx, %ecx
    shl $3, %ecx               # offset to left state
    
    # Extract states
    movsd (%r10, %rax), %xmm0      # rho_L
    movsd (%r9, %rcx), %xmm6       # rho_R
    movsd 8(%r10, %rax), %xmm1     # u_L
    movsd 8(%r9, %rcx), %xmm7      # u_R
    movsd 16(%r10, %rax), %xmm2    # v_L
    movsd 16(%r9, %rcx), %xmm8     # v_R
    movsd 24(%r10, %rax), %xmm3    # w_L
    movsd 24(%r9, %rcx), %xmm9     # w_R
    movsd 32(%r10, %rax), %xmm4    # p_L
    movsd 32(%r9, %rcx), %xmm10    # p_R
    movsd 40(%r10, %rax), %xmm5    # gamma_L
    movsd 40(%r9, %rcx), %xmm11    # gamma_R
    
    # Check for small values
    movsd const_eps36(%rip), %xmm12
    movsd -8(%rbp), %xmm13         # tiny
    maxsd %xmm12, %xmm13
    
    xorpd %xmm14, %xmm14
    ucomisd %xmm13, %xmm0
    jbe .L_flux_zero
    ucomisd %xmm13, %xmm6
    jbe .L_flux_zero
    ucomisd %xmm13, %xmm4
    jbe .L_flux_zero
    ucomisd %xmm13, %xmm10
    jbe .L_flux_zero
    
    # Compute sound speeds
    movapd %xmm5, %xmm12
    mulsd %xmm4, %xmm12
    divsd %xmm0, %xmm12
    sqrtsd %xmm12, %xmm12           # c_L
    
    movapd %xmm11, %xmm13
    mulsd %xmm10, %xmm13
    divsd %xmm6, %xmm13
    sqrtsd %xmm13, %xmm13           # c_R
    
    # SL = min(u_L - c_L, u_R - c_R)
    movapd %xmm1, %xmm14
    subsd %xmm12, %xmm14
    movapd %xmm7, %xmm15
    subsd %xmm13, %xmm15
    minsd %xmm15, %xmm14            # SL
    
    # SR = max(u_L + c_L, u_R + c_R)
    movapd %xmm1, %xmm15
    addsd %xmm12, %xmm15
    movapd %xmm7, %xmm12
    addsd %xmm13, %xmm12
    maxsd %xmm12, %xmm15            # SR
    
    # Compute conservative variables
    sub $80, %rsp
    
    # U_L
    movsd %xmm0, (%rsp)             # rho_L
    movapd %xmm0, %xmm12
    mulsd %xmm1, %xmm12
    movsd %xmm12, 8(%rsp)           # rho_L*u_L
    movapd %xmm0, %xmm12
    mulsd %xmm2, %xmm12
    movsd %xmm12, 16(%rsp)          # rho_L*v_L
    movapd %xmm0, %xmm12
    mulsd %xmm3, %xmm12
    movsd %xmm12, 24(%rsp)          # rho_L*w_L
    
    movsd 48(%r10, %rax), %xmm12    # re_L
    movapd %xmm0, %xmm13
    mulsd %xmm1, %xmm13
    mulsd %xmm1, %xmm13
    movapd %xmm0, %xmm11
    mulsd %xmm2, %xmm11
    mulsd %xmm2, %xmm11
    addsd %xmm11, %xmm13
    movapd %xmm0, %xmm11
    mulsd %xmm3, %xmm11
    mulsd %xmm3, %xmm11
    addsd %xmm11, %xmm13
    mulsd const_half(%rip), %xmm13
    addsd %xmm12, %xmm13
    movsd %xmm13, 32(%rsp)          # E_L
    
    # U_R
    movsd %xmm6, 40(%rsp)           # rho_R
    movapd %xmm6, %xmm12
    mulsd %xmm7, %xmm12
    movsd %xmm12, 48(%rsp)          # rho_R*u_R
    movapd %xmm6, %xmm12
    mulsd %xmm8, %xmm12
    movsd %xmm12, 56(%rsp)          # rho_R*v_R
    movapd %xmm6, %xmm12
    mulsd %xmm9, %xmm12
    movsd %xmm12, 64(%rsp)          # rho_R*w_R
    
    movsd 48(%r9, %rcx), %xmm12     # re_R
    movapd %xmm6, %xmm13
    mulsd %xmm7, %xmm13
    mulsd %xmm7, %xmm13
    movapd %xmm6, %xmm11
    mulsd %xmm8, %xmm11
    mulsd %xmm8, %xmm11
    addsd %xmm11, %xmm13
    movapd %xmm6, %xmm11
    mulsd %xmm9, %xmm11
    mulsd %xmm9, %xmm11
    addsd %xmm11, %xmm13
    mulsd const_half(%rip), %xmm13
    addsd %xmm12, %xmm13
    movsd %xmm13, 72(%rsp)          # E_R
    
    # Compute fluxes F_L and F_R
    movapd %xmm1, %xmm12            # F_L[0] = rho_L*u_L
    mulsd %xmm0, %xmm12
    movsd %xmm12, -8(%rsp)
    
    movapd %xmm7, %xmm12            # F_R[0] = rho_R*u_R
    mulsd %xmm6, %xmm12
    movsd %xmm12, 32(%rsp)
    
    # [1] = rho*u^2 + p
    movapd %xmm0, %xmm12
    mulsd %xmm1, %xmm12
    mulsd %xmm1, %xmm12
    addsd %xmm4, %xmm12
    movsd %xmm12, 0(%rsp)
    
    movapd %xmm6, %xmm12
    mulsd %xmm7, %xmm12
    mulsd %xmm7, %xmm12
    addsd %xmm10, %xmm12
    movsd %xmm12, 40(%rsp)
    
    # [2] = rho*u*v
    movapd %xmm0, %xmm12
    mulsd %xmm1, %xmm12
    mulsd %xmm2, %xmm12
    movsd %xmm12, 8(%rsp)
    
    movapd %xmm6, %xmm12
    mulsd %xmm7, %xmm12
    mulsd %xmm8, %xmm12
    movsd %xmm12, 48(%rsp)
    
    # [3] = rho*u*w
    movapd %xmm0, %xmm12
    mulsd %xmm1, %xmm12
    mulsd %xmm3, %xmm12
    movsd %xmm12, 16(%rsp)
    
    movapd %xmm6, %xmm12
    mulsd %xmm7, %xmm12
    mulsd %xmm9, %xmm12
    movsd %xmm12, 56(%rsp)
    
    # [4] = (E + p)*u
    movsd 32(%rsp), %xmm12
    addsd %xmm4, %xmm12
    mulsd %xmm1, %xmm12
    movsd %xmm12, 24(%rsp)
    
    movsd 72(%rsp), %xmm12
    addsd %xmm10, %xmm12
    mulsd %xmm7, %xmm12
    movsd %xmm12, 64(%rsp)
    
    # HLL flux
    movsd const_eps36(%rip), %xmm11
    xorpd %xmm12, %xmm12
    
    ucomisd %xmm12, %xmm14           # SL >= 0?
    jae .L_use_FL
    
    movsd %xmm15, %xmm13
    ucomisd %xmm12, %xmm13           # SR < 0?
    jb .L_use_FR
    
    # HLL: (SR*F_L - SL*F_R + SR*SL*(U_R - U_L))/(SR - SL)
    movapd %xmm15, %xmm11
    subsd %xmm14, %xmm11             # SR - SL
    divsd %xmm11, %xmm15             # SR/(SR-SL)
    movapd %xmm14, %xmm11
    movsd %xmm11, %xmm12
    negsd %xmm12
    divsd (%rsp), %xmm12             # -SL/(SR-SL)
    movapd %xmm14, %xmm11
    movapd %xmm15, %xmm13
    mulsd %xmm12, %xmm11             # SL*SR/(SR-SL)
    
    movsd -8(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    movsd 32(%rsp), %xmm10
    mulsd %xmm12, %xmm10
    subsd %xmm10, %xmm0
    movsd (%rsp), %xmm10
    subsd 40(%rsp), %xmm10
    mulsd %xmm11, %xmm10
    addsd %xmm10, %xmm0              # flux[0]
    
    jmp .L_store_flux
    
.L_use_FL:
    movsd -8(%rsp), %xmm0
    movsd 0(%rsp), %xmm1
    movsd 8(%rsp), %xmm2
    movsd 16(%rsp), %xmm3
    movsd 24(%rsp), %xmm4
    jmp .L_store_flux
    
.L_use_FR:
    movsd 32(%rsp), %xmm0
    movsd 40(%rsp), %xmm1
    movsd 48(%rsp), %xmm2
    movsd 56(%rsp), %xmm3
    movsd 64(%rsp), %xmm4
    jmp .L_store_flux
    
.L_flux_zero:
    xorpd %xmm0, %xmm0
    xorpd %xmm1, %xmm1
    xorpd %xmm2, %xmm2
    xorpd %xmm3, %xmm3
    xorpd %xmm4, %xmm4
    
.L_store_flux:
    add $80, %rsp
    
    # Add artificial viscosity if needed
    movsd -32(%rbp), %xmm5          # cvisc
    xorpd %xmm6, %xmm6
    ucomisd %xmm6, %xmm5
    je .L_no_visc
    
    # nu = cvisc * max(u_A - u_B, 0) where A=f-1, B=f
    mov %r11d, %eax
    sub $1, %eax
    add $3, %eax
    imul $56, %eax
    
    movsd 8(%r13, %rax), %xmm6      # u[f-1]
    movsd 64(%r13, %rax), %xmm7     # u[f]
    subsd %xmm7, %xmm6
    maxsd %xmm7, %xmm6              # max(u[f-1] - u[f], 0) -- should be 0 if negative
    xorpd %xmm7, %xmm7
    maxsd %xmm7, %xmm6              # ensure >= 0
    mulsd %xmm5, %xmm6              # nu
    
    # Add nu*(C_A - C_B)
    movsd (%r13, %rax), %xmm7
    movsd 56(%r13, %rax), %xmm8
    subsd %xmm8, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm0
    
    movsd 8(%r13, %rax), %xmm7
    movsd 64(%r13, %rax), %xmm8
    subsd %xmm8, %xmm7
    mulsd %xmm6, %xmm7
    movsd (%r13, %rax), %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm1
    
.L_no_visc:
    # Store flux
    mov %r11d, %eax
    imul $5, %eax
    mov %eax, %eax
    shl $3, %eax
    
    movsd %xmm0, (%r15, %rax)
    movsd %xmm1, 8(%r15, %rax)
    movsd %xmm2, 16(%r15, %rax)
    movsd %xmm3, 24(%r15, %rax)
    movsd %xmm4, 32(%r15, %rax)
    
    inc %r11d
    jmp .L_riemann_loop
    
.L_riemann_done:
    
    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
abs_mask: .quad 0x7FFFFFFFFFFFFFFF
const_zero: .double 0.0
const_one: .double 1.0
const_half: .double 0.5
const_minus_one: .double -1.0
const_two: .double 2.0
const_three: .double 3.0
const_four: .double 4.0
const_five: .double 5.0
const_six: .double 6.0
const_seven: .double 7.0
const_eleven: .double 11.0
const_01: .double 0.1
const_03: .double 0.3
const_06: .double 0.6
const_010: .double 0.10
const_025: .double 0.25
const_050: .double 0.50
const_075: .double 0.75
const_085: .double 0.85
const_1312: .double 13.0/12.0
const_eps36: .double 1e-36
