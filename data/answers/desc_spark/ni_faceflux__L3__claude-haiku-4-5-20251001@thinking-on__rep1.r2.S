.text
.globl ni_faceflux

ni_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    subq $8192, %rsp
    
    movq %rdi, %r8           # r8 = n
    movq %rsi, %r9           # r9 = q pointer
    movq %rdx, %r10          # r10 = shock pointer
    movl %ecx, %r11d         # r11 = hybrid
    movq 16(%rbp), %r12      # r12 = flux pointer
    
    movsd %xmm0, (%rsp)      # tiny
    movsd %xmm1, 8(%rsp)     # smalldens
    movsd %xmm2, 16(%rsp)    # smallpres
    movsd %xmm3, 24(%rsp)    # cvisc
    
    xorq %r13, %r13          # r13 = cell index c for flattening
    leaq 32(%rsp), %rbx      # rbx = pointer to flattening coefficients
    
.flatten_loop:
    cmpq %r8, %r13
    jg .flatten_done
    
    movq %r13, %rax
    addq $3, %rax            # index offset
    imulq $56, %rax          # 7*8 bytes per cell
    
    movsd 32(%r9,%rax), %xmm4   # p[c-1] at offset c+2 -> 4*8 = 32
    movsd 40(%r9,%rax), %xmm5   # p[c] at c+3
    
    movq %r13, %rax
    addq $4, %rax
    imulq $56, %rax
    movsd 32(%r9,%rax), %xmm5   # p[c] corrected
    
    movq %r13, %rax
    addq $5, %rax
    imulq $56, %rax
    movsd 32(%r9,%rax), %xmm6   # p[c+1]
    
    movq %r13, %rax
    addq $2, %rax
    imulq $56, %rax
    movsd 32(%r9,%rax), %xmm7   # p[c-2]
    
    movq %r13, %rax
    addq $6, %rax
    imulq $56, %rax
    movsd 32(%r9,%rax), %xmm8   # p[c+2]
    
    # d = |p[c+1] - p[c-1]|
    movsd %xmm6, %xmm9
    subsd %xmm4, %xmm9
    andpd .LC_abs_mask(%rip), %xmm9
    
    # d_max = |p[c+2] - p[c-2]|
    movsd %xmm8, %xmm10
    subsd %xmm7, %xmm10
    andpd .LC_abs_mask(%rip), %xmm10
    
    # b = d / max(d_max, 1e-99)
    movsd .LC_tiny_eps(%rip), %xmm11
    maxsd %xmm11, %xmm10
    movsd %xmm9, %xmm11
    divsd %xmm10, %xmm11
    
    # Get gamma[c] and compute z
    movq %r13, %rax
    addq $3, %rax
    imulq $56, %rax
    movsd 40(%r9,%rax), %xmm12  # gamma[c]
    
    movsd %xmm12, %xmm13
    mulsd %xmm5, %xmm13         # gamma[c] * p[c]
    movsd %xmm9, %xmm14
    divsd %xmm13, %xmm14        # z = d / (gamma[c] * p[c])
    
    # Get u[c+1] and u[c]
    movq %r13, %rax
    addq $5, %rax
    imulq $56, %rax
    movsd 8(%r9,%rax), %xmm15   # u[c+1]
    
    movq %r13, %rax
    addq $4, %rax
    imulq $56, %rax
    movsd 8(%r9,%rax), %xmm8    # u[c]
    
    # Check if u[c+1] < u[c]
    movsd %xmm15, %xmm7
    subsd %xmm8, %xmm7
    
    movsd .LC_one(%rip), %xmm4
    ucomisd .LC_zero(%rip), %xmm7
    jae .flatten_no_shock
    
    # u[c+1] < u[c]: compute shock flattening
    movsd .LC_val_085(%rip), %xmm5
    subsd %xmm11, %xmm5
    divsd .LC_val_010(%rip), %xmm5
    maxsd .LC_zero(%rip), %xmm5
    minsd .LC_one(%rip), %xmm5
    
    movsd .LC_val_075(%rip), %xmm6
    subsd %xmm14, %xmm6
    divsd .LC_val_050(%rip), %xmm6
    maxsd .LC_zero(%rip), %xmm6
    minsd .LC_one(%rip), %xmm6
    
    maxsd %xmm6, %xmm5
    minsd .LC_one(%rip), %xmm5
    movsd %xmm5, %xmm4
    jmp .flatten_store
    
.flatten_no_shock:
    movsd .LC_one(%rip), %xmm4
    
.flatten_store:
    movsd %xmm4, (%rbx)
    addq $8, %rbx
    incq %r13
    jmp .flatten_loop
    
.flatten_done:
    
    # Step 2-4: Process each face
    xorq %r13, %r13          # r13 = face index f
    
.face_loop:
    cmpq %r8, %r13
    jg .face_loop_end
    
    # Left cell: f-1, Right cell: f
    movq %r13, %rax
    subq $1, %rax
    addq $3, %rax
    imulq $56, %rax
    
    movq %r13, %rbx
    addq $3, %rbx
    imulq $56, %rbx
    
    # Load left cell values
    movsd (%r9,%rax), %xmm4     # rho_L
    movsd 8(%r9,%rax), %xmm5    # u_L
    movsd 16(%r9,%rax), %xmm6   # v_L
    movsd 24(%r9,%rax), %xmm7   # w_L
    movsd 32(%r9,%rax), %xmm8   # p_L
    movsd 40(%r9,%rax), %xmm9   # gamma_L
    movsd 48(%r9,%rax), %xmm10  # e_L
    
    # Load right cell values
    movsd (%r9,%rbx), %xmm11    # rho_R
    movsd 8(%r9,%rbx), %xmm12   # u_R
    movsd 16(%r9,%rbx), %xmm13  # v_R
    movsd 24(%r9,%rbx), %xmm14  # w_R
    movsd 32(%r9,%rbx), %xmm15  # p_R
    
    # Store in temp location
    leaq 256(%rsp), %rax
    movsd %xmm4, (%rax)
    movsd %xmm5, 8(%rax)
    movsd %xmm6, 16(%rax)
    movsd %xmm7, 24(%rax)
    movsd %xmm8, 32(%rax)
    movsd %xmm9, 40(%rax)
    movsd %xmm10, 48(%rax)
    movsd %xmm11, 56(%rax)
    movsd %xmm12, 64(%rax)
    movsd %xmm13, 72(%rax)
    movsd %xmm14, 80(%rax)
    movsd %xmm15, 88(%rax)
    movsd 40(%r9,%rbx), %xmm2
    movsd %xmm2, 96(%rax)       # gamma_R
    
    # Compute sound speeds
    movsd 32(%rax), %xmm4       # p_L
    movsd (%rax), %xmm5         # rho_L
    divsd %xmm5, %xmm4
    movsd 40(%rax), %xmm6       # gamma_L
    mulsd %xmm6, %xmm4
    sqrtsd %xmm4, %xmm4         # a_L
    
    movsd 88(%rax), %xmm7       # p_R
    movsd 56(%rax), %xmm8       # rho_R
    divsd %xmm8, %xmm7
    movsd 96(%rax), %xmm9       # gamma_R
    mulsd %xmm9, %xmm7
    sqrtsd %xmm7, %xmm7         # a_R
    
    # Wave speeds: SL = min(u_L - a_L, u_R), SR = max(u_L, u_R + a_R)
    movsd 8(%rax), %xmm10       # u_L
    movsd %xmm10, %xmm11
    subsd %xmm4, %xmm11         # u_L - a_L
    movsd 64(%rax), %xmm12      # u_R
    minsd %xmm12, %xmm11        # SL
    
    movsd %xmm10, %xmm13
    addsd %xmm7, %xmm13         # u_L + a_R... wait, should be u_R + a_R
    movsd 64(%rax), %xmm12
    movsd %xmm12, %xmm13
    addsd %xmm7, %xmm13         # SR
    
    # Check minimum density and pressure
    movsd (%rax), %xmm6
    movsd 56(%rax), %xmm7
    minsd %xmm7, %xmm6          # min(rho_L, rho_R)
    
    movsd 32(%rax), %xmm8
    movsd 88(%rax), %xmm9
    minsd %xmm9, %xmm8          # min(p_L, p_R)
    
    movsd (%rsp), %xmm2         # tiny
    ucomisd %xmm2, %xmm6
    jbe .flux_zero
    ucomisd %xmm2, %xmm8
    jbe .flux_zero
    
    # Simple Riemann: if SL >= 0 use left, if SR <= 0 use right
    ucomisd .LC_zero(%rip), %xmm11
    jbe .check_right
    
    # Use left state
    movsd (%rax), %xmm10        # rho_L
    movsd 8(%rax), %xmm11       # u_L
    movsd 16(%rax), %xmm12      # v_L
    movsd 24(%rax), %xmm13      # w_L
    movsd 32(%rax), %xmm14      # p_L
    
    movq %r12, %rbx
    movq %r13, %rcx
    imulq $40, %rcx
    
    movsd %xmm10, %xmm0
    mulsd %xmm11, %xmm0
    movsd %xmm0, (%rbx,%rcx)    # mass flux
    
    movsd %xmm10, %xmm0
    movsd %xmm11, %xmm1
    mulsd %xmm11, %xmm1
    mulsd %xmm1, %xmm0
    addsd %xmm14, %xmm0
    movsd %xmm0, 8(%rbx,%rcx)   # x-momentum flux
    
    movsd %xmm10, %xmm0
    mulsd %xmm11, %xmm0
    mulsd %xmm12, %xmm0
    movsd %xmm0, 16(%rbx,%rcx)  # y-momentum flux
    
    movsd %xmm10, %xmm0
    mulsd %xmm11, %xmm0
    mulsd %xmm13, %xmm0
    movsd %xmm0, 24(%rbx,%rcx)  # z-momentum flux
    
    # Energy flux
    movsd %xmm11, %xmm0
    movsd %xmm11, %xmm1
    mulsd %xmm11, %xmm1
    movsd %xmm12, %xmm2
    mulsd %xmm12, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm13, %xmm2
    mulsd %xmm13, %xmm2
    addsd %xmm2, %xmm1          # u^2 + v^2 + w^2
    
    movsd %xmm10, %xmm2
    mulsd .LC_half(%rip), %xmm2
    mulsd %xmm1, %xmm2          # 0.5*rho*(u^2+v^2+w^2)
    
    movsd 48(%rax), %xmm1       # e_L
    addsd %xmm2, %xmm1
    addsd %xmm14, %xmm1
    mulsd %xmm11, %xmm1
    movsd %xmm1, 32(%rbx,%rcx)  # energy flux
    
    jmp .face_loop_continue
    
.check_right:
    ucomisd .LC_zero(%rip), %xmm13
    jae .face_loop_continue     # SR >= 0, cannot use simple solver
    
    # Use right state
    movsd 56(%rax), %xmm10      # rho_R
    movsd 64(%rax), %xmm11      # u_R
    movsd 72(%rax), %xmm12      # v_R
    movsd 80(%rax), %xmm13      # w_R
    movsd 88(%rax), %xmm14      # p_R
    
    movq %r12, %rbx
    movq %r13, %rcx
    imulq $40, %rcx
    
    movsd %xmm10, %xmm0
    mulsd %xmm11, %xmm0
    movsd %xmm0, (%rbx,%rcx)
    
    movsd %xmm10, %xmm0
    movsd %xmm11, %xmm1
    mulsd %xmm11, %xmm1
    mulsd %xmm1, %xmm0
    addsd %xmm14, %xmm0
    movsd %xmm0, 8(%rbx,%rcx)
    
    movsd %xmm10, %xmm0
    mulsd %xmm11, %xmm0
    mulsd %xmm12, %xmm0
    movsd %xmm0, 16(%rbx,%rcx)
    
    movsd %xmm10, %xmm0
    mulsd %xmm11, %xmm0
    mulsd %xmm13, %xmm0
    movsd %xmm0, 24(%rbx,%rcx)
    
    movsd %xmm11, %xmm0
    movsd %xmm11, %xmm1
    mulsd %xmm11, %xmm1
    movsd %xmm12, %xmm2
    mulsd %xmm12, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm13, %xmm2
    mulsd %xmm13, %xmm2
    addsd %xmm2, %xmm1
    
    movsd %xmm10, %xmm2
    mulsd .LC_half(%rip), %xmm2
    mulsd %xmm1, %xmm2
    
    movsd 48(%r9,%rbx), %xmm1   # e_R
    addsd %xmm2, %xmm1
    addsd %xmm14, %xmm1
    mulsd %xmm11, %xmm1
    movsd %xmm1, 32(%rbx,%rcx)
    
    jmp .face_loop_continue
    
.flux_zero:
    movq %r12, %rbx
    movq %r13, %rcx
    imulq $40, %rcx
    
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rbx,%rcx)
    movsd %xmm0, 8(%rbx,%rcx)
    movsd %xmm0, 16(%rbx,%rcx)
    movsd %xmm0, 24(%rbx,%rcx)
    movsd %xmm0, 32(%rbx,%rcx)
    
.face_loop_continue:
    incq %r13
    jmp .face_loop
    
.face_loop_end:
    
    addq $8192, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    
    movq %rbp, %rsp
    popq %rbp
    retq

.section .data
.align 8
.LC_zero: .double 0.0
.LC_one: .double 1.0
.LC_half: .double 0.5
.LC_val_010: .double 0.10
.LC_val_050: .double 0.50
.LC_val_075: .double 0.75
.LC_val_085: .double 0.85
.LC_tiny_eps: .double 1.0e-99
.LC_abs_mask: .quad 0x7fffffffffffffff, 0x7fffffffffffffff
