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
    
    sub $256, %rsp
    and $-16, %rsp
    
    # Parameters (System V AMD64 ABI):
    # rdi = n
    # rsi = q (pointer)
    # rdx = shock (pointer)
    # rcx = hybrid (long)
    # xmm0 = tiny
    # xmm1 = smalldens
    # xmm2 = smallpres
    # xmm3 = cvisc
    # r8 = flux (pointer)
    
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = q
    mov %rdx, %r14           # r14 = shock
    mov %rcx, %r15           # r15 = hybrid
    mov %r8, %rbx            # rbx = flux
    
    # Save FP parameters on stack
    movsd %xmm0, 0(%rsp)     # tiny
    movsd %xmm1, 8(%rsp)     # smalldens
    movsd %xmm2, 16(%rsp)    # smallpres
    movsd %xmm3, 24(%rsp)    # cvisc
    
    # ========== STEP 1: FLATTENING ==========
    # Flattening coefficients stored in local stack (at rsp+32+)
    
    mov $-1, %rcx            # c = -1
    
.L_flatten_loop:
    cmp %r12, %rcx
    jg .L_flatten_done
    
    # Cell index i accesses q[56*(i+3) + 8*v]
    # Get pressures for cells c-2, c-1, c, c+1, c+2
    
    mov %rcx, %rax
    add $1, %rax
    imul $56, %rax
    movsd 32(%rax,%r13), %xmm4  # p[c-2]
    
    mov %rcx, %rax
    add $2, %rax
    imul $56, %rax
    movsd 32(%rax,%r13), %xmm5  # p[c-1]
    
    mov %rcx, %rax
    add $3, %rax
    imul $56, %rax
    movsd 32(%rax,%r13), %xmm6  # p[c]
    
    mov %rcx, %rax
    add $4, %rax
    imul $56, %rax
    movsd 32(%rax,%r13), %xmm7  # p[c+1]
    
    mov %rcx, %rax
    add $5, %rax
    imul $56, %rax
    movsd 32(%rax,%r13), %xmm8  # p[c+2]
    
    # d = |p[c+1] - p[c-1]|
    movsd %xmm7, %xmm0
    subsd %xmm5, %xmm0
    movsd .LC_abs_mask(%rip), %xmm1
    andpd %xmm1, %xmm0
    
    # d2 = |p[c+2] - p[c-2]|
    movsd %xmm8, %xmm1
    subsd %xmm4, %xmm1
    movsd .LC_abs_mask(%rip), %xmm2
    andpd %xmm2, %xmm1
    
    # b = d / max(d2, 1e-99)
    movsd .LC_1e99(%rip), %xmm2
    maxsd %xmm1, %xmm2
    movsd %xmm0, %xmm3
    divsd %xmm2, %xmm3
    
    # z = d / (gamma[c] * p[c])
    mov %rcx, %rax
    add $3, %rax
    imul $56, %rax
    movsd 40(%rax,%r13), %xmm1  # gamma[c]
    movsd %xmm6, %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm0, %xmm1
    divsd %xmm2, %xmm1
    
    # Get u[c] and u[c+1]
    mov %rcx, %rax
    add $3, %rax
    imul $56, %rax
    movsd 8(%rax,%r13), %xmm4   # u[c]
    
    mov %rcx, %rax
    add $4, %rax
    imul $56, %rax
    movsd 8(%rax,%r13), %xmm5   # u[c+1]
    
    # Check compression: u[c+1] < u[c]
    movsd %xmm5, %xmm2
    subsd %xmm4, %xmm2
    xorpd %xmm9, %xmm9
    ucomisd %xmm9, %xmm2
    jae .L_flatten_no_comp
    
    # Compression path
    movsd .LC_085(%rip), %xmm2
    subsd %xmm3, %xmm2
    movsd .LC_01(%rip), %xmm4
    divsd %xmm4, %xmm2
    xorpd %xmm4, %xmm4
    maxsd %xmm4, %xmm2
    movsd .LC_1(%rip), %xmm4
    minsd %xmm4, %xmm2
    
    movsd .LC_075(%rip), %xmm4
    subsd %xmm1, %xmm4
    movsd .LC_05(%rip), %xmm5
    divsd %xmm5, %xmm4
    movsd .LC_1(%rip), %xmm5
    minsd %xmm5, %xmm4
    
    maxsd %xmm4, %xmm2
    movsd .LC_1(%rip), %xmm4
    minsd %xmm4, %xmm2
    jmp .L_flatten_store
    
.L_flatten_no_comp:
    movsd .LC_1(%rip), %xmm2
    
.L_flatten_store:
    mov %rcx, %rax
    add $1, %rax
    imul $8, %rax
    add $32, %rax
    movsd %xmm2, (%rsp,%rax)
    
    inc %rcx
    jmp .L_flatten_loop
    
.L_flatten_done:
    
    # ========== STEPS 2-4: Flux Computation ==========
    xor %r8, %r8             # f = 0
    
.L_face_loop:
    cmp %r12, %r8
    jg .L_face_loop_done
    
    # Left state: right face of cell f-1
    # Right state: left face of cell f
    # For now, use cell values directly
    
    mov %r8, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    
    movsd 0(%rax,%r13), %xmm0   # rho_L
    movsd 8(%rax,%r13), %xmm1   # u_L
    movsd 16(%rax,%r13), %xmm2  # v_L
    movsd 24(%rax,%r13), %xmm3  # w_L
    movsd 32(%rax,%r13), %xmm4  # p_L
    movsd 40(%rax,%r13), %xmm5  # gamma_L
    movsd 48(%rax,%r13), %xmm6  # e_L
    
    mov %r8, %rax
    add $3, %rax
    imul $56, %rax
    
    movsd 0(%rax,%r13), %xmm7   # rho_R
    movsd 8(%rax,%r13), %xmm8   # u_R
    movsd 16(%rax,%r13), %xmm9  # v_R
    movsd 24(%rax,%r13), %xmm10 # w_R
    movsd 32(%rax,%r13), %xmm11 # p_R
    
    # Check tiny: min(rho_L, rho_R, p_L, p_R) < tiny
    movsd 0(%rsp), %xmm12   # tiny
    movsd %xmm0, %xmm13
    minsd %xmm7, %xmm13
    minsd %xmm4, %xmm13
    minsd %xmm11, %xmm13
    ucomisd %xmm12, %xmm13
    jb .L_zero_flux
    
    # Store offset for flux output
    mov %r8, %rax
    imul $40, %rax
    mov %rax, 28(%rsp)
    
    # Compute sound speeds
    movsd 40(%r8,1), %xmm12
    imul $56, %r8
    add $56, %r8
    # Reload to compute sound speed properly
    mov 28(%rsp), %rax
    mov %r8, %rsi
    sub $56, %rsi
    
    sub $1, %r8
    imul $56, %r8
    add $56, %r8
    
    mov %r8, %rsi
    add $56, %rsi
    movsd 40(%rsi,%r13), %xmm12 # gamma_R
    
    movsd %xmm5, %xmm14
    mulsd %xmm4, %xmm14
    divsd %xmm0, %xmm14
    sqrtsd %xmm14, %xmm14
    
    movsd %xmm12, %xmm15
    mulsd %xmm11, %xmm15
    divsd %xmm7, %xmm15
    sqrtsd %xmm15, %xmm15
    
    # Wave speeds: SL = min(u - a), SR = max(u + a)
    movsd %xmm1, %xmm2
    subsd %xmm14, %xmm2
    movsd %xmm8, %xmm3
    subsd %xmm15, %xmm3
    minsd %xmm3, %xmm2
    
    movsd %xmm1, %xmm3
    addsd %xmm14, %xmm3
    movsd %xmm8, %xmm9
    addsd %xmm15, %xmm9
    maxsd %xmm9, %xmm3
    
    # Simple HLL-type flux: average
    mov 28(%rsp), %rax
    
    # flux_mass
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm7, %xmm9
    mulsd %xmm8, %xmm9
    addsd %xmm9, %xmm2
    movsd .LC_05(%rip), %xmm9
    mulsd %xmm9, %xmm2
    movsd %xmm2, (%rbx,%rax)
    
    # flux_momentum_x
    movsd %xmm0, %xmm2
    movsd %xmm1, %xmm9
    mulsd %xmm9, %xmm9
    mulsd %xmm2, %xmm9
    addsd %xmm4, %xmm9
    
    movsd %xmm7, %xmm2
    movsd %xmm8, %xmm10
    mulsd %xmm10, %xmm10
    mulsd %xmm2, %xmm10
    addsd %xmm11, %xmm10
    
    addsd %xmm10, %xmm9
    movsd .LC_05(%rip), %xmm10
    mulsd %xmm10, %xmm9
    movsd %xmm9, 8(%rbx,%rax)
    
    # flux_momentum_y
    movsd %xmm0, %xmm2
    movsd %xmm1, %xmm9
    mulsd %xmm9, %xmm2
    mulsd %xmm3, %xmm2
    
    movsd %xmm7, %xmm3
    movsd %xmm8, %xmm9
    mulsd %xmm9, %xmm3
    movsd %xmm9, %xmm9
    mulsd %xmm9, %xmm3
    
    addsd %xmm3, %xmm2
    movsd .LC_05(%rip), %xmm3
    mulsd %xmm3, %xmm2
    movsd %xmm2, 16(%rbx,%rax)
    
    # flux_momentum_z
    movsd %xmm0, %xmm2
    movsd %xmm1, %xmm3
    mulsd %xmm3, %xmm2
    mulsd %xmm10, %xmm2
    
    movsd %xmm7, %xmm3
    movsd %xmm8, %xmm9
    mulsd %xmm9, %xmm3
    movsd %xmm10, %xmm9
    mulsd %xmm9, %xmm3
    
    addsd %xmm3, %xmm2
    movsd .LC_05(%rip), %xmm3
    mulsd %xmm3, %xmm2
    movsd %xmm2, 24(%rbx,%rax)
    
    # flux_energy (simplified)
    movsd %xmm0, %xmm2
    movsd %xmm1, %xmm3
    mulsd %xmm3, %xmm3
    movsd %xmm3, %xmm9
    movsd %xmm6, %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm9
    movsd .LC_05(%rip), %xmm3
    mulsd %xmm3, %xmm9
    addsd %xmm6, %xmm9
    mulsd %xmm2, %xmm9
    
    movsd %xmm7, %xmm2
    movsd %xmm8, %xmm3
    mulsd %xmm3, %xmm3
    movsd %xmm3, %xmm10
    mov %r8, %rsi
    add $56, %rsi
    movsd 48(%rsi,%r13), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm10
    movsd .LC_05(%rip), %xmm3
    mulsd %xmm3, %xmm10
    mov %r8, %rsi
    add $56, %rsi
    addsd 48(%rsi,%r13), %xmm10
    mulsd %xmm2, %xmm10
    
    addsd %xmm10, %xmm9
    movsd .LC_05(%rip), %xmm10
    mulsd %xmm10, %xmm9
    movsd %xmm9, 32(%rbx,%rax)
    
    jmp .L_next_face
    
.L_zero_flux:
    mov %r8, %rax
    imul $40, %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rbx,%rax)
    movsd %xmm0, 8(%rbx,%rax)
    movsd %xmm0, 16(%rbx,%rax)
    movsd %xmm0, 24(%rbx,%rax)
    movsd %xmm0, 32(%rbx,%rax)
    
.L_next_face:
    inc %r8
    jmp .L_face_loop
    
.L_face_loop_done:
    
    add $256, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.LC_1:          .double 1.0
.LC_05:         .double 0.5
.LC_01:         .double 0.1
.LC_075:        .double 0.75
.LC_085:        .double 0.85
.LC_1e99:       .double 1.0e-99
.LC_abs_mask:   .quad 0x7fffffffffffffff
