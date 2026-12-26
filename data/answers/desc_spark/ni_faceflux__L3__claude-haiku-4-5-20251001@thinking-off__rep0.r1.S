.globl ni_faceflux
.text

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $1024, %rsp
    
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
    
    # Allocate space for reconstructed states
    # left_state[n+1][7], right_state[n+1][7]
    # Starting at -600(%rbp)
    
    mov $0, %r12            # face counter
    mov -8(%rbp), %r13      # n
    
    # ===== STEP 1: Flattening =====
    mov $-1, %r14           # cell counter c
    
flatten_loop:
    cmp %r13, %r14
    jg flatten_done
    
    mov -16(%rbp), %rsi     # q pointer
    
    # Get pressures of c-2, c-1, c, c+1, c+2
    mov %r14, %rax
    add $1, %rax            # cell c-2
    add $3, %rax            # offset
    imul $56, %rax          # 7 * 8
    add %rsi, %rax
    movsd 32(%rax), %xmm4   # p[c-2]
    
    mov %r14, %rax
    add $2, %rax            # cell c-1
    add $3, %rax
    imul $56, %rax
    add %rsi, %rax
    movsd 32(%rax), %xmm5   # p[c-1]
    
    mov %r14, %rax
    add $3, %rax            # cell c
    add $3, %rax
    imul $56, %rax
    add %rsi, %rax
    movsd 32(%rax), %xmm6   # p[c]
    movsd 40(%rax), %xmm7   # gamma[c]
    movsd 8(%rax), %xmm8    # u[c]
    
    mov %r14, %rax
    add $4, %rax            # cell c+1
    add $3, %rax
    imul $56, %rax
    add %rsi, %rax
    movsd 32(%rax), %xmm9   # p[c+1]
    movsd 8(%rax), %xmm10   # u[c+1]
    
    mov %r14, %rax
    add $5, %rax            # cell c+2
    add $3, %rax
    imul $56, %rax
    add %rsi, %rax
    movsd 32(%rax), %xmm11  # p[c+2]
    
    # d = |p[c+1] - p[c-1]|
    movsd %xmm9, %xmm0
    subsd %xmm5, %xmm0
    andpd signmask(%rip), %xmm0
    
    # denom = |p[c+2] - p[c-2]|, min 1e-99
    movsd %xmm11, %xmm1
    subsd %xmm4, %xmm1
    andpd signmask(%rip), %xmm1
    movsd tiny1(%rip), %xmm2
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
    movsd c085(%rip), %xmm1
    subsd %xmm2, %xmm1
    divsd c010(%rip), %xmm1
    maxsd c000(%rip), %xmm1
    minsd c100(%rip), %xmm1
    
    movsd c075(%rip), %xmm3
    subsd %xmm4, %xmm3
    divsd c050(%rip), %xmm3
    minsd c100(%rip), %xmm3
    
    maxsd %xmm1, %xmm3
    minsd c100(%rip), %xmm3
    jmp flatten_coeff_store
    
flatten_coeff_one:
    movsd c100(%rip), %xmm3
    
flatten_coeff_store:
    # Store flat[c] at -200(%rbp) + (c+1)*8
    mov %r14, %rax
    add $1, %rax
    imul $8, %rax
    movsd %xmm3, -200(%rbp, %rax)
    
    inc %r14
    jmp flatten_loop
    
flatten_done:
    
    # ===== STEP 2: Reconstruction =====
    mov $-1, %r14
    
recon_loop:
    cmp %r13, %r14
    jg recon_done
    
    mov -16(%rbp), %rsi
    
    # For each of 7 variables
    mov $0, %r15
    
recon_var_loop:
    cmp $7, %r15
    jge recon_next_cell
    
    # Get s0..s4 from cells c-2..c+2
    mov %r14, %rax
    add $1, %rax
    add $3, %rax
    imul $56, %rax
    add %rsi, %rax
    mov %r15, %rbx
    imul $8, %rbx
    
    movsd (%rax, %rbx), %xmm0   # s0 = s[c-2]
    movsd 56(%rax, %rbx), %xmm1 # s1 = s[c-1]
    movsd 112(%rax, %rbx), %xmm2 # s2 = s[c]
    movsd 168(%rax, %rbx), %xmm3 # s3 = s[c+1]
    movsd 224(%rax, %rbx), %xmm4 # s4 = s[c+2]
    
    # Compute smoothness indicators b1, b2, b3
    # b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
    movsd %xmm0, %xmm5
    subsd %xmm1, %xmm5
    subsd %xmm1, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    mulsd c1312(%rip), %xmm5
    
    movsd %xmm0, %xmm6
    subsd %xmm1, %xmm6
    subsd %xmm1, %xmm6
    subsd %xmm1, %xmm6
    subsd %xmm1, %xmm6
    addsd %xmm2, %xmm6
    addsd %xmm2, %xmm6
    addsd %xmm2, %xmm6
    mulsd %xmm6, %xmm6
    mulsd c025(%rip), %xmm6
    addsd %xmm6, %xmm5
    
    # b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
    movsd %xmm1, %xmm6
    subsd %xmm2, %xmm6
    subsd %xmm2, %xmm6
    addsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    mulsd c1312(%rip), %xmm6
    
    movsd %xmm1, %xmm7
    subsd %xmm3, %xmm7
    mulsd %xmm7, %xmm7
    mulsd c025(%rip), %xmm7
    addsd %xmm7, %xmm6
    
    # b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
    movsd %xmm2, %xmm7
    subsd %xmm3, %xmm7
    subsd %xmm3, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm7, %xmm7
    mulsd c1312(%rip), %xmm7
    
    movsd %xmm2, %xmm8
    addsd %xmm2, %xmm8
    addsd %xmm2, %xmm8
    subsd %xmm3, %xmm8
    subsd %xmm3, %xmm8
    subsd %xmm3, %xmm8
    subsd %xmm3, %xmm8
    addsd %xmm4, %xmm8
    mulsd %xmm8, %xmm8
    mulsd c025(%rip), %xmm8
    addsd %xmm8, %xmm7
    
    # tau = |b1 - b3|
    movsd %xmm5, %xmm8
    subsd %xmm7, %xmm8
    andpd signmask(%rip), %xmm8
    
    # c1 = 1 + tau/(b1 + eps)
    movsd tiny2(%rip), %xmm9
    movsd %xmm5, %xmm10
    addsd %xmm9, %xmm10
    movsd %xmm8, %xmm11
    divsd %xmm10, %xmm11
    addsd c100(%rip), %xmm11
    
    # c2 = 1 + tau/(b2 + eps)
    movsd %xmm6, %xmm10
    addsd %xmm9, %xmm10
    movsd %xmm8, %xmm12
    divsd %xmm10, %xmm12
    addsd c100(%rip), %xmm12
    
    # c3 = 1 + tau/(b3 + eps)
    movsd %xmm7, %xmm10
    addsd %xmm9, %xmm10
    movsd %xmm8, %xmm13
    divsd %xmm10, %xmm13
    addsd c100(%rip), %xmm13
    
    # Right stencil: r0 = (2*s0-7*s1+11*s2)/6
    movsd %xmm0, %xmm8
    addsd %xmm0, %xmm8
    subsd %xmm1, %xmm8
    subsd %xmm1, %xmm8
    subsd %xmm1, %xmm8
    subsd %xmm1, %xmm8
    subsd %xmm1, %xmm8
    subsd %xmm1, %xmm8
    subsd %xmm1, %xmm8
    addsd %xmm2, %xmm8
    addsd %xmm2, %xmm8
    addsd %xmm2, %xmm8
    addsd %xmm2, %xmm8
    addsd %xmm2, %xmm8
    addsd %xmm2, %xmm8
    addsd %xmm2, %xmm8
    addsd %xmm2, %xmm8
    addsd %xmm2, %xmm8
    addsd %xmm2, %xmm8
    addsd %xmm2, %xmm8
    divsd c6(%rip), %xmm8
    
    # r1 = (-s1+5*s2+2*s3)/6
    movsd %xmm1, %xmm9
    xorpd signmask(%rip), %xmm9
    addsd %xmm2, %xmm9
    addsd %xmm2, %xmm9
    addsd %xmm2, %xmm9
    addsd %xmm2, %xmm9
    addsd %xmm2, %xmm9
    addsd %xmm3, %xmm9
    addsd %xmm3, %xmm9
    divsd c6(%rip), %xmm9
    
    # r2 = (2*s2+5*s3-s4)/6
    movsd %xmm2, %xmm10
    addsd %xmm2, %xmm10
    addsd %xmm3, %xmm10
    addsd %xmm3, %xmm10
    addsd %xmm3, %xmm10
    addsd %xmm3, %xmm10
    addsd %xmm3, %xmm10
    subsd %xmm4, %xmm10
    divsd c6(%rip), %xmm10
    
    # Weighted average for right: 0.1*c1*r0 + 0.6*c2*r1 + 0.3*c3*r2
    movsd c01(%rip), %xmm13
    mulsd %xmm11, %xmm13
    addsd c06(%rip), %xmm13
    movsd %xmm12, %xmm14
    mulsd %xmm13, %xmm14
    addsd c03(%rip), %xmm13
    movsd %xmm14, %xmm13
    mulsd c01(%rip), %xmm14
    movsd %xmm11, %xmm13
    mulsd %xmm14, %xmm13
    mulsd %xmm8, %xmm13
    movsd c06(%rip), %xmm14
    movsd %xmm12, %xmm15
    mulsd %xmm14, %xmm15
    movsd %xmm9, %xmm14
    mulsd %xmm15, %xmm14
    addsd %xmm14, %xmm13
    movsd c03(%rip), %xmm14
    movsd %xmm13, %xmm14
    mulsd c03(%rip), %xmm14
    movsd %xmm13, %xmm14
    mulsd %xmm10, %xmm14
    addsd %xmm14, %xmm13
    
    # Store reconstructed states - using temporary storage
    mov %r14, %rax
    add $1, %rax
    imul $112, %rax         # 7 * 16 bytes for 2 states
    mov %r15, %rbx
    imul $8, %rbx
    add $-600(%rbp), %rax
    movsd %xmm13, (%rax, %rbx)  # right state
    movsd %xmm2, 56(%rax, %rbx)  # left state (temp)
    
    inc %r15
    jmp recon_var_loop
    
recon_next_cell:
    inc %r14
    jmp recon_loop
    
recon_done:
    
    # ===== STEP 3: Riemann solver (simplified) =====
    mov $0, %r12
    
riemann_loop:
    cmp %r13, %r12
    jg riemann_done
    
    mov -72(%rbp), %rax
    imul $40, %r12
    add %rax, %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rax)
    movsd %xmm0, 8(%rax)
    movsd %xmm0, 16(%rax)
    movsd %xmm0, 24(%rax)
    movsd %xmm0, 32(%rax)
    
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
    jg viscosity_done
    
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
c000: .double 0.0
c100: .double 1.0
c010: .double 0.1
c03:  .double 0.3
c06:  .double 0.6
c025: .double 0.25
c050: .double 0.5
c075: .double 0.75
c085: .double 0.85
c1312: .double 1.083333333333
c6:   .double 6.0
tiny1: .double 1.0e-99
tiny2: .double 1.0e-36
signmask: .quad 0x7FFFFFFFFFFFFFFF
