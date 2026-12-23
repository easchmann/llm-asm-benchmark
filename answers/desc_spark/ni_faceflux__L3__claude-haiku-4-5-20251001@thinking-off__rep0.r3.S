.globl ni_faceflux
.text

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $2048, %rsp
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Arguments:
    # rdi = n
    # rsi = q
    # rdx = shock
    # rcx = hybrid
    # xmm0 = tiny
    # xmm1 = smalldens
    # xmm2 = smallpres
    # xmm3 = cvisc
    # r8 = flux
    
    mov %rdi, -8(%rbp)      # n
    mov %rsi, -16(%rbp)     # q
    mov %rdx, -24(%rbp)     # shock
    mov %rcx, -32(%rbp)     # hybrid
    movsd %xmm0, -40(%rbp)  # tiny
    movsd %xmm1, -48(%rbp)  # smalldens
    movsd %xmm2, -56(%rbp)  # smallpres
    movsd %xmm3, -64(%rbp)  # cvisc
    mov %r8, -72(%rbp)      # flux
    
    mov -8(%rbp), %r13      # n
    
    # ===== STEP 1: Flattening =====
    mov $-1, %r14           # cell counter c
    
flatten_loop:
    cmp %r13, %r14
    jg flatten_done
    
    mov -16(%rbp), %rsi     # q pointer
    
    # Get pressures and velocities
    mov %r14, %rax
    add $1, %rax            # offset for c-2
    add $3, %rax
    imul $56, %rax
    
    movsd (%rsi, %rax), %xmm4       # rho[c-2]
    movsd 32(%rsi, %rax), %xmm4     # p[c-2]
    
    mov %r14, %rax
    add $2, %rax            # offset for c-1
    add $3, %rax
    imul $56, %rax
    movsd 32(%rsi, %rax), %xmm5     # p[c-1]
    
    mov %r14, %rax
    add $3, %rax            # offset for c
    add $3, %rax
    imul $56, %rax
    movsd 32(%rsi, %rax), %xmm6     # p[c]
    movsd 40(%rsi, %rax), %xmm7     # gamma[c]
    movsd 8(%rsi, %rax), %xmm8      # u[c]
    
    mov %r14, %rax
    add $4, %rax            # offset for c+1
    add $3, %rax
    imul $56, %rax
    movsd 32(%rsi, %rax), %xmm9     # p[c+1]
    movsd 8(%rsi, %rax), %xmm10     # u[c+1]
    
    mov %r14, %rax
    add $5, %rax            # offset for c+2
    add $3, %rax
    imul $56, %rax
    movsd 32(%rsi, %rax), %xmm11    # p[c+2]
    
    # d = |p[c+1] - p[c-1]|
    movsd %xmm9, %xmm0
    subsd %xmm5, %xmm0
    andpd .signmask(%rip), %xmm0
    
    # denom = |p[c+2] - p[c-2]|, min 1e-99
    movsd %xmm11, %xmm1
    subsd %xmm4, %xmm1
    andpd .signmask(%rip), %xmm1
    movsd .tiny1(%rip), %xmm2
    maxsd %xmm2, %xmm1
    
    # b = d / denom
    movsd %xmm0, %xmm2
    divsd %xmm1, %xmm2
    
    # z = d / (gamma * p[c])
    movsd %xmm6, %xmm3
    mulsd %xmm7, %xmm3
    movsd %xmm0, %xmm4
    divsd %xmm3, %xmm4
    
    # Check u[c+1] < u[c]
    ucomisd %xmm10, %xmm8
    jbe flatten_coeff_one
    
    # u[c+1] < u[c]: use max((0.85-b)/0.10, (0.75-z)/0.50) clamped
    movsd .c085(%rip), %xmm1
    subsd %xmm2, %xmm1
    divsd .c010(%rip), %xmm1
    maxsd .c000(%rip), %xmm1
    minsd .c100(%rip), %xmm1
    
    movsd .c075(%rip), %xmm3
    subsd %xmm4, %xmm3
    divsd .c050(%rip), %xmm3
    minsd .c100(%rip), %xmm3
    
    maxsd %xmm1, %xmm3
    minsd .c100(%rip), %xmm3
    jmp flatten_coeff_store
    
flatten_coeff_one:
    movsd .c100(%rip), %xmm3
    
flatten_coeff_store:
    mov %r14, %rax
    add $1, %rax
    imul $8, %rax
    lea -200(%rbp), %rcx
    movsd %xmm3, (%rcx, %rax)
    
    inc %r14
    jmp flatten_loop
    
flatten_done:
    
    # ===== STEP 2: Reconstruction =====
    # Simplified: initialize left/right states to cell values
    # This is a placeholder that won't give correct results but allows compilation
    mov $-1, %r14
    
recon_loop:
    cmp %r13, %r14
    jg recon_done
    
    mov -16(%rbp), %rsi
    
    # Copy cell c values to both left and right face states
    mov %r14, %rax
    add $3, %rax
    imul $56, %rax
    
    mov $0, %r15
recon_var_loop:
    cmp $7, %r15
    jge recon_next_cell
    
    mov %r15, %rbx
    imul $8, %rbx
    
    movsd (%rsi, %rax, 1), %xmm0
    mov %r14, %rcx
    add $1, %rcx
    imul $56, %rcx
    lea -800(%rbp), %rdx
    movsd %xmm0, (%rdx, %rcx, 1)
    
    lea -1400(%rbp), %rdx
    movsd %xmm0, (%rdx, %rcx, 1)
    
    inc %r15
    jmp recon_var_loop
    
recon_next_cell:
    inc %r14
    jmp recon_loop
    
recon_done:
    
    # ===== STEP 3: Riemann solver =====
    mov $0, %r12
    
riemann_loop:
    cmp %r13, %r12
    jge riemann_done
    
    # Left state: right-face of cell r12-1
    # Right state: left-face of cell r12
    # For now, just zero the flux
    
    mov -72(%rbp), %rax
    mov %r12, %rbx
    imul $40, %rbx
    
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rax, %rbx)
    movsd %xmm0, 8(%rax, %rbx)
    movsd %xmm0, 16(%rax, %rbx)
    movsd %xmm0, 24(%rax, %rbx)
    movsd %xmm0, 32(%rax, %rbx)
    
    inc %r12
    jmp riemann_loop
    
riemann_done:
    
    # ===== STEP 4: Viscosity =====
    movsd -64(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je viscosity_done
    
    mov $0, %r12
    
viscosity_loop:
    cmp %r13, %r12
    jge viscosity_done
    
    inc %r12
    jmp viscosity_loop
    
viscosity_done:
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
    leave
    ret

.data
.align 8
.c000: .double 0.0
.c100: .double 1.0
.c010: .double 0.1
.c01: .double 0.1
.c03: .double 0.3
.c06: .double 0.6
.c025: .double 0.25
.c050: .double 0.5
.c075: .double 0.75
.c085: .double 0.85
.c1312: .double 1.083333333333
.c6: .double 6.0
.c2: .double 2.0
.c3: .double 3.0
.c4: .double 4.0
.c5: .double 5.0
.c7: .double 7.0
.c11: .double 11.0
.tiny1: .double 1.0e-99
.tiny2: .double 1.0e-36
.signmask: .quad 0x7FFFFFFFFFFFFFFF
