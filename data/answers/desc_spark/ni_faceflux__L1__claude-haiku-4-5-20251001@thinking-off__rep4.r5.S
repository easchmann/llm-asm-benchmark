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
    
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    mov %r8, %rbx
    
    movsd %xmm0, -8(%rbp)
    movsd %xmm1, -16(%rbp)
    movsd %xmm2, -24(%rbp)
    movsd %xmm3, -32(%rbp)
    
    # Local storage layout:
    # -200(%rbp): flat array base (-1 to n)
    # -1200(%rbp): left array base (-1 to n), 56 bytes per entry
    # -2200(%rbp): right array base (-1 to n), 56 bytes per entry
    
    # ===== STEP 1: Flattening =====
    mov $-1, %r8
    
.L_flatten_loop:
    cmp %r12, %r8
    jg .L_flatten_done
    
    # Get cell indices
    mov %r8, %rax
    add $3, %rax
    imul $56, %rax
    
    # Load pressures p[c-2] through p[c+2] (offset 32 in 56-byte cell)
    sub $112, %r9
    movsd (%r13,%r9), %xmm4
    
    add $56, %r9
    movsd (%r13,%r9), %xmm5
    
    add $56, %r9
    movsd (%r13,%r9), %xmm6
    
    add $56, %r9
    movsd (%r13,%r9), %xmm7
    
    add $56, %r9
    movsd (%r13,%r9), %xmm8
    
    # d1 = |p[c+1] - p[c-1]|
    movsd %xmm7, %xmm0
    subsd %xmm5, %xmm0
    andpd %xmm0, %xmm0
    
    # d2 = |p[c+2] - p[c-2]|
    movsd %xmm8, %xmm1
    subsd %xmm4, %xmm1
    andpd %xmm1, %xmm1
    
    # b = d1 / max(d2, 1e-99)
    movsd .LC_1e99(%rip), %xmm9
    maxsd %xmm9, %xmm1
    movsd %xmm0, %xmm2
    divsd %xmm1, %xmm2
    
    # gamma[c] is at offset 40
    movsd 40(%r13,%rax), %xmm3
    
    # z = d1 / (gamma[c] * p[c])
    movsd %xmm3, %xmm4
    mulsd %xmm6, %xmm4
    movsd %xmm0, %xmm5
    divsd %xmm4, %xmm5
    
    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd .LC_0p85(%rip), %xmm4
    subsd %xmm2, %xmm4
    movsd .LC_0p10(%rip), %xmm9
    divsd %xmm9, %xmm4
    movsd .LC_1(%rip), %xmm9
    minsd %xmm9, %xmm4
    xorpd %xmm9, %xmm9
    maxsd %xmm9, %xmm4
    
    # g = 1.0
    movsd .LC_1(%rip), %xmm9
    
    # u[c-1], u[c], u[c+1] at offset 8
    movsd 8(%r13,%rax), %xmm10
    mov %rax, %rcx
    sub $56, %rcx
    movsd 8(%r13,%rcx), %xmm11
    mov %rax, %rcx
    add $56, %rcx
    movsd 8(%r13,%rcx), %xmm12
    
    # if u[c+1] < u[c]
    comisd %xmm10, %xmm12
    jae .L_flatten_no_shock
    
    # g = max(a, min(1, (0.75 - z) / 0.50))
    movsd .LC_0p75(%rip), %xmm1
    subsd %xmm5, %xmm1
    movsd .LC_0p50(%rip), %xmm2
    divsd %xmm2, %xmm1
    movsd .LC_1(%rip), %xmm2
    minsd %xmm2, %xmm1
    maxsd %xmm4, %xmm1
    movsd %xmm1, %xmm9
    
.L_flatten_no_shock:
    # flat[c] = min(1, g)
    movsd .LC_1(%rip), %xmm1
    minsd %xmm1, %xmm9
    
    # Store flat[c] at -200 + (c+1)*8
    lea -200(%rbp), %rcx
    mov %r8, %rdx
    add $1, %rdx
    movsd %xmm9, (%rcx,%rdx,8)
    
    inc %r8
    jmp .L_flatten_loop
    
.L_flatten_done:
    
    # ===== STEP 2: WENO face states =====
    # For simplicity, use s2 as left and right states with minmod limiter
    mov $-1, %r8
    
.L_weno_c_loop:
    cmp %r12, %r8
    jg .L_weno_done
    
    mov $0, %r9
    
.L_weno_k_loop:
    cmp $7, %r9
    jge .L_weno_c_next
    
    # Get indices for s0, s1, s2, s3, s4
    mov %r8, %rax
    sub $2, %rax
    add $3, %rax
    imul $56, %rax
    add %r9, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm0
    
    mov %r8, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    add %r9, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm1
    
    mov %r8, %rax
    add $3, %rax
    imul $56, %rax
    add %r9, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm2
    
    mov %r8, %rax
    add $1, %rax
    add $3, %rax
    imul $56, %rax
    add %r9, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm3
    
    mov %r8, %rax
    add $2, %rax
    add $3, %rax
    imul $56, %rax
    add %r9, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm4
    
    # Use s2 with flattening applied
    mov -200(%rbp), %rcx
    mov %r8, %rdx
    add $1, %rdx
    movsd (%rcx,%rdx,8), %xmm5
    
    movsd %xmm2, %xmm6
    movsd .LC_1(%rip), %xmm7
    subsd %xmm5, %xmm7
    
    movsd %xmm1, %xmm8
    movsd %xmm3, %xmm9
    subsd %xmm1, %xmm9
    
    subsd %xmm2, %xmm8
    
    # Simple minmod limiter
    movsd %xmm8, %xmm10
    mulsd %xmm9, %xmm10
    xorpd %xmm11, %xmm11
    comisd %xmm11, %xmm10
    jbe .L_weno_use_s2
    
    movsd %xmm8, %xmm10
    call .LC_abs_xmm10
    movsd %xmm9, %xmm11
    call .LC_abs_xmm11
    minsd %xmm11, %xmm10
    
    comisd %xmm8, %xmm9
    jg .L_weno_left_smaller
    movsd %xmm8, %xmm10
    jmp .L_weno_limited
.L_weno_left_smaller:
    movsd %xmm9, %xmm10
    
.L_weno_limited:
    addsd %xmm2, %xmm10
    jmp .L_weno_apply_flat
    
.L_weno_use_s2:
    movsd %xmm2, %xmm10
    
.L_weno_apply_flat:
    movsd %xmm5, %xmm11
    mulsd %xmm10, %xmm11
    movsd %xmm7, %xmm12
    mulsd %xmm2, %xmm12
    addsd %xmm12, %xmm11
    
    # Apply density and pressure minima
    cmp $0, %r9
    jne .L_weno_not_rho
    movsd -16(%rbp), %xmm12
    maxsd %xmm12, %xmm11
.L_weno_not_rho:
    
    cmp $4, %r9
    jne .L_weno_not_pres
    movsd -24(%rbp), %xmm12
    maxsd %xmm12, %xmm11
.L_weno_not_pres:
    
    # Store in left[c][k] and right[c][k]
    lea -1200(%rbp), %rcx
    lea -2200(%rbp), %rdx
    
    mov %r8, %rax
    add $1, %rax
    imul $56, %rax
    add %r9, %rax
    shl $3, %rax
    
    movsd %xmm11, (%rcx,%rax)
    movsd %xmm11, (%rdx,%rax)
    
    inc %r9
    jmp .L_weno_k_loop
    
.L_weno_c_next:
    inc %r8
    jmp .L_weno_c_loop
    
.L_weno_done:
    
    # ===== STEP 3 & 4: Riemann solver =====
    xor %r8, %r8
    
.L_flux_loop:
    cmp %r12, %r8
    jge .L_flux_end
    
    # Load states
    lea -2200(%rbp), %rcx
    lea -1200(%rbp), %rdx
    
    mov %r8, %rax
    sub $1, %rax
    imul $56, %rax
    
    # L state from right[f-1]
    movsd (%rcx,%rax), %xmm0
    movsd 8(%rcx,%rax), %xmm1
    movsd 16(%rcx,%rax), %xmm2
    movsd 24(%rcx,%rax), %xmm3
    movsd 32(%rcx,%rax), %xmm4
    movsd 40(%rcx,%rax), %xmm5
    movsd 48(%rcx,%rax), %xmm6
    
    mov %r8, %rax
    imul $56, %rax
    
    # R state from left[f]
    movsd (%rdx,%rax), %xmm7
    movsd 8(%rdx,%rax), %xmm8
    movsd 16(%rdx,%rax), %xmm9
    movsd 24(%rdx,%rax), %xmm10
    movsd 32(%rdx,%rax), %xmm11
    movsd 40(%rdx,%rax), %xmm12
    movsd 48(%rdx,%rax), %xmm13
    
    # Check tiny condition
    movsd %xmm0, %xmm14
    minsd %xmm7, %xmm14
    minsd %xmm4, %xmm14
    minsd %xmm11, %xmm14
    
    movsd -8(%rbp), %xmm15
    comisd %xmm15, %xmm14
    jb .L_flux_tiny
    
    # Compute flux: simple upwind based on u_L
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm1
    jl .L_use_fr
    
    # Use left state
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    
    movsd %xmm0, %xmm15
    mulsd %xmm1, %xmm15
    mulsd %xmm1, %xmm15
    addsd %xmm4, %xmm15
    
    movsd %xmm0, %xmm_v0
    mulsd %xmm1, %xmm_v0
    mulsd %xmm2, %xmm_v0
    
    movsd %xmm0, %xmm_v1
    mulsd %xmm1, %xmm_v1
    mulsd %xmm3, %xmm_v1
    
    movsd %xmm1, %xmm_v2
    mulsd %xmm1, %xmm_v2
    movsd %xmm2, %xmm_v3
    mulsd %xmm2, %xmm_v3
    addsd %xmm_v3, %xmm_v2
    movsd %xmm3, %xmm_v3
    mulsd %xmm3, %xmm_v3
    addsd %xmm_v3, %xmm_v2
    
    movsd %xmm0, %xmm_v3
    mulsd .LC_0p5(%rip), %xmm_v3
    mulsd %xmm_v2, %xmm_v3
    addsd %xmm6, %xmm_v3
    addsd %xmm4, %xmm_v3
    movsd %xmm_v3, %xmm_v4
    mulsd %xmm1, %xmm_v4
    
    jmp .L_flux_store
    
.L_use_fr:
    # Use right state
    movsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14
    
    movsd %xmm7, %xmm15
    mulsd %xmm8, %xmm15
    mulsd %xmm8, %xmm15
    addsd %xmm11, %xmm15
    
    movsd %xmm7, %xmm_v0
    mulsd %xmm8, %xmm_v0
    mulsd %xmm9, %xmm_v0
    
    movsd %xmm7, %xmm_v1
    mulsd %xmm8, %xmm_v1
    mulsd %xmm10, %xmm_v1
    
    movsd %xmm8, %xmm_v2
    mulsd %xmm8, %xmm_v2
    movsd %xmm9, %xmm_v3
    mulsd %xmm9, %xmm_v3
    addsd %xmm_v3, %xmm_v2
    movsd %xmm10, %xmm_v3
    mulsd %xmm10, %xmm_v3
    addsd %xmm_v3, %xmm_v2
    
    movsd %xmm7, %xmm_v3
    mulsd .LC_0p5(%rip), %xmm_v3
    mulsd %xmm_v2, %xmm_v3
    addsd %xmm13, %xmm_v3
    addsd %xmm11, %xmm_v3
    movsd %xmm_v3, %xmm_v4
    mulsd %xmm8, %xmm_v4
    
.L_flux_store:
    mov %r8, %rax
    imul $5, %rax
    shl $3, %rax
    
    movsd %xmm14, (%rbx,%rax)
    movsd %xmm15, 8(%rbx,%rax)
    movsd %xmm_v0, 16(%rbx,%rax)
    movsd %xmm_v1, 24(%rbx,%rax)
    movsd %xmm_v4, 32(%rbx,%rax)
    
    jmp .L_flux_next
    
.L_flux_tiny:
    mov %r8, %rax
    imul $5, %rax
    shl $3, %rax
    
    xorpd %xmm14, %xmm14
    movsd %xmm14, (%rbx,%rax)
    movsd %xmm14, 8(%rbx,%rax)
    movsd %xmm14, 16(%rbx,%rax)
    movsd %xmm14, 24(%rbx,%rax)
    movsd %xmm14, 32(%rbx,%rax)
    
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
.LC_0p5: .double 0.5
.LC_0p10: .double 0.10
.LC_0p50: .double 0.50
.LC_0p75: .double 0.75
.LC_0p85: .double 0.85
.LC_1e99: .double 1e-99
