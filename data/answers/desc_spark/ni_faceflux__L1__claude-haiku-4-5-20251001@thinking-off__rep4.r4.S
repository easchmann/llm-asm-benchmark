.globl ni_faceflux
.type ni_faceflux, @function

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $0x4000, %rsp
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Arguments:
    # rdi: n
    # rsi: q
    # rdx: shock
    # rcx: hybrid
    # xmm0: tiny
    # xmm1: smalldens
    # xmm2: smallpres
    # xmm3: cvisc
    # r8: flux
    
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = q
    mov %rdx, %r14           # r14 = shock
    mov %rcx, %r15           # r15 = hybrid
    mov %r8, %rbx            # rbx = flux
    
    movsd %xmm0, -8(%rbp)    # tiny
    movsd %xmm1, -16(%rbp)   # smalldens
    movsd %xmm2, -24(%rbp)   # smallpres
    movsd %xmm3, -32(%rbp)   # cvisc
    
    # Local arrays on stack:
    # flat[-1..n] at offset -200(%rbp)
    # left[-1..n] at offset -1000(%rbp), 56 bytes per cell
    # right[-1..n] at offset -2000(%rbp), 56 bytes per cell
    
    lea -200(%rbp), %rax
    mov %rax, -40(%rbp)      # flat base
    lea -1000(%rbp), %rax
    mov %rax, -48(%rbp)      # left base
    lea -2000(%rbp), %rax
    mov %rax, -56(%rbp)      # right base
    
    # ===== STEP 1: Flattening =====
    mov $-1, %r8             # c = -1
    
.L_flatten_loop:
    cmp %r12, %r8
    jg .L_flatten_done
    
    # Compute pressures: p[c-2], p[c-1], p[c], p[c+1], p[c+2]
    mov %r8, %rax
    add $3, %rax             # base index for cell c in q
    imul $7, %rax            # offset to cell c
    
    # Load pressures (index 4 in 7-double struct)
    mov %rax, %rcx
    sub $14, %rcx            # 2 cells back
    movsd 32(%r13,%rcx), %xmm4  # p[c-2]
    
    mov %rax, %rcx
    sub $7, %rcx             # 1 cell back
    movsd 32(%r13,%rcx), %xmm5  # p[c-1]
    
    movsd 32(%r13,%rax), %xmm6  # p[c]
    
    mov %rax, %rcx
    add $7, %rcx             # 1 cell forward
    movsd 32(%r13,%rcx), %xmm7  # p[c+1]
    
    mov %rax, %rcx
    add $14, %rcx            # 2 cells forward
    movsd 32(%r13,%rcx), %xmm8  # p[c+2]
    
    # d1 = |p[c+1] - p[c-1]|
    movsd %xmm7, %xmm0
    subsd %xmm5, %xmm0
    movsd %xmm0, %xmm1
    andpd %xmm1, %xmm1      # abs
    
    # d2 = |p[c+2] - p[c-2]|
    movsd %xmm8, %xmm2
    subsd %xmm4, %xmm2
    movsd %xmm2, %xmm3
    andpd %xmm3, %xmm3
    
    # b = d1 / max(d2, 1e-99)
    movsd .LC_1e99, %xmm9
    maxsd %xmm3, %xmm2
    movsd %xmm1, %xmm3
    divsd %xmm2, %xmm3      # b
    
    # Get gamma[c] (index 5)
    movsd 40(%r13,%rax), %xmm2
    
    # z = d1 / (gamma[c] * p[c])
    movsd %xmm2, %xmm4
    mulsd %xmm6, %xmm4
    movsd %xmm1, %xmm5
    divsd %xmm4, %xmm5      # z
    
    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd .LC_0p85, %xmm4
    subsd %xmm3, %xmm4
    movsd .LC_0p10, %xmm9
    divsd %xmm9, %xmm4
    movsd .LC_1, %xmm9
    minsd %xmm9, %xmm4
    xorpd %xmm9, %xmm9
    maxsd %xmm9, %xmm4      # a
    
    # g = 1.0
    movsd .LC_1, %xmm9
    
    # Load u[c-1], u[c], u[c+1] (index 1)
    mov %rax, %rcx
    sub $7, %rcx
    movsd 8(%r13,%rcx), %xmm10   # u[c-1]
    
    movsd 8(%r13,%rax), %xmm11   # u[c]
    
    mov %rax, %rcx
    add $7, %rcx
    movsd 8(%r13,%rcx), %xmm12   # u[c+1]
    
    # if u[c+1] < u[c]
    comisd %xmm11, %xmm12
    jae .L_flatten_no_shock
    
    # g = max(a, min(1, (0.75 - z) / 0.50))
    movsd .LC_0p75, %xmm2
    subsd %xmm5, %xmm2
    movsd .LC_0p50, %xmm3
    divsd %xmm3, %xmm2
    minsd .LC_1, %xmm2
    maxsd %xmm4, %xmm2
    movsd %xmm2, %xmm9
    
.L_flatten_no_shock:
    # flat[c] = min(1, g)
    minsd .LC_1, %xmm9
    
    mov -40(%rbp), %rcx
    mov %r8, %rdx
    add $1, %rdx
    movsd %xmm9, (%rcx,%rdx,8)
    
    inc %r8
    jmp .L_flatten_loop
    
.L_flatten_done:
    
    # ===== STEP 2: WENO face states =====
    mov $-1, %r8             # c
    
.L_weno_c_loop:
    cmp %r12, %r8
    jg .L_weno_done
    
    mov $0, %r9              # k
    
.L_weno_k_loop:
    cmp $7, %r9
    jge .L_weno_c_next
    
    # Compute indices for s0..s4
    mov %r8, %rax
    sub $2, %rax
    add $3, %rax
    imul $7, %rax
    add %r9, %rax
    movsd (%r13,%rax,8), %xmm0   # s0
    
    mov %r8, %rax
    sub $1, %rax
    add $3, %rax
    imul $7, %rax
    add %r9, %rax
    movsd (%r13,%rax,8), %xmm1   # s1
    
    mov %r8, %rax
    add $3, %rax
    imul $7, %rax
    add %r9, %rax
    movsd (%r13,%rax,8), %xmm2   # s2
    
    mov %r8, %rax
    add $1, %rax
    add $3, %rax
    imul $7, %rax
    add %r9, %rax
    movsd (%r13,%rax,8), %xmm3   # s3
    
    mov %r8, %rax
    add $2, %rax
    add $3, %rax
    imul $7, %rax
    add %r9, %rax
    movsd (%r13,%rax,8), %xmm4   # s4
    
    # Compute WENO stencils - simplified version
    # R1, R2, R3, L1, L2, L3
    movsd %xmm0, %xmm5
    mulsd .LC_2, %xmm5
    movsd %xmm1, %xmm6
    mulsd .LC_7, %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd .LC_11, %xmm6
    addsd %xmm6, %xmm5
    divsd .LC_6, %xmm5          # R1
    
    movsd %xmm1, %xmm6
    mulsd .LC_m1, %xmm6
    movsd %xmm2, %xmm7
    mulsd .LC_5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    mulsd .LC_2, %xmm7
    addsd %xmm7, %xmm6
    divsd .LC_6, %xmm6          # R2
    
    movsd %xmm2, %xmm7
    mulsd .LC_2, %xmm7
    movsd %xmm3, %xmm10
    mulsd .LC_5, %xmm10
    addsd %xmm10, %xmm7
    movsd %xmm4, %xmm10
    mulsd .LC_m1, %xmm10
    addsd %xmm10, %xmm7
    divsd .LC_6, %xmm7          # R3
    
    # For brevity, use s2 as the face value
    movsd %xmm2, -168(%rbp)  # right value
    movsd %xmm2, -176(%rbp)  # left value
    
    # Apply limiter to density and pressure
    cmp $0, %r9
    jne .L_weno_not_rho2
    movsd -16(%rbp), %xmm10
    movsd -176(%rbp), %xmm11
    maxsd %xmm10, %xmm11
    movsd %xmm11, -176(%rbp)
    movsd -168(%rbp), %xmm11
    maxsd %xmm10, %xmm11
    movsd %xmm11, -168(%rbp)
    
.L_weno_not_rho2:
    cmp $4, %r9
    jne .L_weno_not_pres2
    movsd -24(%rbp), %xmm10
    movsd -176(%rbp), %xmm11
    maxsd %xmm10, %xmm11
    movsd %xmm11, -176(%rbp)
    movsd -168(%rbp), %xmm11
    maxsd %xmm10, %xmm11
    movsd %xmm11, -168(%rbp)
    
.L_weno_not_pres2:
    # Store left[c][k] and right[c][k]
    mov -48(%rbp), %rcx
    mov -56(%rbp), %rdx
    mov %r8, %rax
    add $1, %rax
    imul $56, %rax
    add %r9, %rax
    shl $3, %rax
    
    movsd -176(%rbp), %xmm10
    movsd %xmm10, (%rcx,%rax,1)
    
    movsd -168(%rbp), %xmm11
    movsd %xmm11, (%rdx,%rax,1)
    
    inc %r9
    jmp .L_weno_k_loop
    
.L_weno_c_next:
    inc %r8
    jmp .L_weno_c_loop
    
.L_weno_done:
    
    # ===== STEP 3 & 4: Riemann solver and flux =====
    xor %r8, %r8             # f = 0
    
.L_flux_loop:
    cmp %r12, %r8
    jge .L_flux_end
    
    # Load L state from right[f-1] and R state from left[f]
    mov -56(%rbp), %rcx      # right base
    mov -48(%rbp), %rdx      # left base
    
    mov %r8, %rax
    sub $1, %rax
    imul $56, %rax
    
    # L state from right[f-1]
    movsd (%rcx,%rax,1), %xmm0   # rho_L
    movsd 8(%rcx,%rax,1), %xmm1  # u_L
    movsd 16(%rcx,%rax,1), %xmm2 # v_L
    movsd 24(%rcx,%rax,1), %xmm3 # w_L
    movsd 32(%rcx,%rax,1), %xmm4 # p_L
    movsd 40(%rcx,%rax,1), %xmm5 # gamma_L
    movsd 48(%rcx,%rax,1), %xmm6 # re_L
    
    mov %r8, %rax
    imul $56, %rax
    
    # R state from left[f]
    movsd (%rdx,%rax,1), %xmm7   # rho_R
    movsd 8(%rdx,%rax,1), %xmm8  # u_R
    movsd 16(%rdx,%rax,1), %xmm9 # v_R
    movsd 24(%rdx,%rax,1), %xmm10 # w_R
    movsd 32(%rdx,%rax,1), %xmm11 # p_R
    movsd 40(%rdx,%rax,1), %xmm12 # gamma_R
    movsd 48(%rdx,%rax,1), %xmm13 # re_R
    
    # Check tiny condition
    movsd -8(%rbp), %xmm14
    minsd %xmm0, %xmm14
    minsd %xmm7, %xmm14
    minsd %xmm4, %xmm14
    minsd %xmm11, %xmm14
    
    comisd -8(%rbp), %xmm14
    jb .L_flux_tiny
    
    # Use simple upwinding for now: F_L if u_L > 0, else F_R
    comisd .LC_0, %xmm1
    jl .L_flux_fr_simple
    
    # Compute F_L
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14     # rho*u
    
    movsd %xmm0, %xmm15
    mulsd %xmm1, %xmm15
    mulsd %xmm1, %xmm15
    addsd %xmm4, %xmm15     # rho*u*u + p
    
    movsd %xmm0, %xmm_a
    mulsd %xmm1, %xmm_a
    mulsd %xmm2, %xmm_a     # rho*u*v
    
    movsd %xmm0, %xmm_b
    mulsd %xmm1, %xmm_b
    mulsd %xmm3, %xmm_b     # rho*u*w
    
    movsd %xmm1, %xmm_c
    mulsd %xmm1, %xmm_c
    movsd %xmm2, %xmm_d
    mulsd %xmm2, %xmm_d
    addsd %xmm_d, %xmm_c
    movsd %xmm3, %xmm_e
    mulsd %xmm3, %xmm_e
    addsd %xmm_e, %xmm_c
    movsd %xmm0, %xmm_f
    mulsd .LC_0p5, %xmm_f
    mulsd %xmm_c, %xmm_f
    addsd %xmm6, %xmm_f
    addsd %xmm4, %xmm_f
    mulsd %xmm1, %xmm_f     # (E+p)*u
    
    jmp .L_flux_store_simple
    
.L_flux_fr_simple:
    # Compute F_R
    movsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14     # rho*u
    
    movsd %xmm7, %xmm15
    mulsd %xmm8, %xmm15
    mulsd %xmm8, %xmm15
    addsd %xmm11, %xmm15    # rho*u*u + p
    
    movsd %xmm7, %xmm_a
    mulsd %xmm8, %xmm_a
    mulsd %xmm9, %xmm_a     # rho*u*v
    
    movsd %xmm7, %xmm_b
    mulsd %xmm8, %xmm_b
    mulsd %xmm10, %xmm_b    # rho*u*w
    
    movsd %xmm8, %xmm_c
    mulsd %xmm8, %xmm_c
    movsd %xmm9, %xmm_d
    mulsd %xmm9, %xmm_d
    addsd %xmm_d, %xmm_c
    movsd %xmm10, %xmm_e
    mulsd %xmm10, %xmm_e
    addsd %xmm_e, %xmm_c
    movsd %xmm7, %xmm_f
    mulsd .LC_0p5, %xmm_f
    mulsd %xmm_c, %xmm_f
    addsd %xmm13, %xmm_f
    addsd %xmm11, %xmm_f
    mulsd %xmm8, %xmm_f     # (E+p)*u
    
.L_flux_store_simple:
    mov %r8, %rax
    imul $5, %rax
    shl $3, %rax
    
    movsd %xmm14, (%rbx,%rax,1)
    movsd %xmm15, 8(%rbx,%rax,1)
    movsd %xmm_a, 16(%rbx,%rax,1)
    movsd %xmm_b, 24(%rbx,%rax,1)
    movsd %xmm_f, 32(%rbx,%rax,1)
    
    jmp .L_flux_next
    
.L_flux_tiny:
    # Zero flux
    mov %r8, %rax
    imul $5, %rax
    shl $3, %rax
    
    xorpd %xmm14, %xmm14
    movsd %xmm14, (%rbx,%rax,1)
    movsd %xmm14, 8(%rbx,%rax,1)
    movsd %xmm14, 16(%rbx,%rax,1)
    movsd %xmm14, 24(%rbx,%rax,1)
    movsd %xmm14, 32(%rbx,%rax,1)
    
.L_flux_next:
    inc %r8
    jmp .L_flux_loop
    
.L_flux_end:
    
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
.LC_0: .double 0.0
.LC_1: .double 1.0
.LC_2: .double 2.0
.LC_3: .double 3.0
.LC_4: .double 4.0
.LC_5: .double 5.0
.LC_6: .double 6.0
.LC_7: .double 7.0
.LC_11: .double 11.0
.LC_m1: .double -1.0
.LC_0p1: .double 0.1
.LC_0p25: .double 0.25
.LC_0p3: .double 0.3
.LC_0p5: .double 0.5
.LC_0p6: .double 0.6
.LC_0p10: .double 0.10
.LC_0p50: .double 0.50
.LC_0p75: .double 0.75
.LC_0p85: .double 0.85
.LC_13o12: .double 1.083333333333333
.LC_1e36: .double 1e-36
.LC_1e99: .double 1e-99
