.globl ni_faceflux
.text

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $8192, %rsp
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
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
    
    mov %rdi, %r13          # n
    mov %rsi, %r12          # q
    mov %rdx, %r11          # shock
    mov %rcx, %r10          # hybrid
    movsd %xmm0, -8(%rbp)   # tiny
    movsd %xmm1, -16(%rbp)  # smalldens
    movsd %xmm2, -24(%rbp)  # smallpres
    movsd %xmm3, -32(%rbp)  # cvisc
    mov %r8, %r9            # flux
    
    # Local storage layout (from rbp):
    # -8: tiny
    # -16: smalldens
    # -24: smallpres
    # -32: cvisc
    # -40 to -40-8*(n+3): flattening coefficients (for cells -1 to n)
    # Offset to flattening: -40
    
    # ===== STEP 1: Flattening =====
    mov $-1, %r14           # cell counter c
    
flatten_loop:
    cmp %r13, %r14
    jg flatten_done
    
    # Get indices for cells c-2, c-1, c, c+1, c+2
    mov %r14, %rax
    add $3, %rax
    mov %rax, %rbx          # c+3 (absolute index in q array)
    
    # Load pressures and velocities
    # q[7*(i+3)+v]: density=0, u=1, v=2, w=3, p=4, gamma=5, energy=6
    
    # p[c-2] at q[7*(c+1)+4]
    mov %rbx, %rax
    sub $2, %rax
    imul $7, %rax
    imul $8, %rax
    movsd 32(%r12, %rax), %xmm4    # p[c-2]
    
    # p[c-1] at q[7*(c+2)+4]
    mov %rbx, %rax
    sub $1, %rax
    imul $7, %rax
    imul $8, %rax
    movsd 32(%r12, %rax), %xmm5    # p[c-1]
    
    # p[c], gamma[c], u[c]
    mov %rbx, %rax
    imul $7, %rax
    imul $8, %rax
    movsd 32(%r12, %rax), %xmm6    # p[c]
    movsd 40(%r12, %rax), %xmm7    # gamma[c]
    movsd 8(%r12, %rax), %xmm8     # u[c]
    
    # p[c+1], u[c+1]
    mov %rbx, %rax
    add $1, %rax
    imul $7, %rax
    imul $8, %rax
    movsd 32(%r12, %rax), %xmm9    # p[c+1]
    movsd 8(%r12, %rax), %xmm10    # u[c+1]
    
    # p[c+2]
    mov %rbx, %rax
    add $2, %rax
    imul $7, %rax
    imul $8, %rax
    movsd 32(%r12, %rax), %xmm11   # p[c+2]
    
    # d = |p[c+1] - p[c-1]|
    movsd %xmm9, %xmm0
    subsd %xmm5, %xmm0
    movsd %xmm0, %xmm1
    xorpd %xmm2, %xmm2
    cmpsd $1, %xmm1, %xmm2         # if xmm0 < 0, set xmm2 to all 1s
    andpd %xmm2, %xmm0
    movsd %xmm9, %xmm1
    subsd %xmm5, %xmm1
    movsd %xmm1, %xmm2
    xorpd %xmm3, %xmm3
    cmpsd $2, %xmm2, %xmm3
    andpd %xmm3, %xmm1
    orpd %xmm1, %xmm0               # abs value
    
    # denom = max(|p[c+2] - p[c-2]|, 1e-99)
    movsd %xmm11, %xmm1
    subsd %xmm4, %xmm1
    movsd %xmm1, %xmm2
    xorpd %xmm3, %xmm3
    cmpsd $2, %xmm2, %xmm3
    andpd %xmm3, %xmm1
    movsd %xmm11, %xmm2
    subsd %xmm4, %xmm2
    movsd %xmm2, %xmm3
    xorpd %xmm4, %xmm4
    cmpsd $1, %xmm3, %xmm4
    andpd %xmm4, %xmm2
    orpd %xmm2, %xmm1               # abs value
    
    movsd -1e-99@GOTPCREL(%rip), %xmm2
    movsd (%rip), %xmm2
    .quad 0x0
    .align 8
    movsd $1.0e-99, %xmm2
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
    ucomisd %xmm8, %xmm10
    jnb flatten_coeff_one
    
    # u[c+1] < u[c]
    movsd $0.85, %xmm1
    subsd %xmm2, %xmm1
    movsd $0.10, %xmm3
    divsd %xmm3, %xmm1
    maxsd $0.0, %xmm1
    minsd $1.0, %xmm1
    
    movsd $0.75, %xmm3
    subsd %xmm4, %xmm3
    movsd $0.50, %xmm5
    divsd %xmm5, %xmm3
    minsd $1.0, %xmm3
    
    maxsd %xmm1, %xmm3
    minsd $1.0, %xmm3
    jmp flatten_coeff_store
    
flatten_coeff_one:
    movsd $1.0, %xmm3
    
flatten_coeff_store:
    mov %r14, %rax
    add $1, %rax
    imul $8, %rax
    movsd %xmm3, -40(%rbp, %rax)
    
    inc %r14
    jmp flatten_loop
    
flatten_done:
    
    # ===== STEP 2: Reconstruction =====
    mov $-1, %r14           # cell counter
    
recon_loop:
    cmp %r13, %r14
    jg recon_done
    
    mov %r14, %rbx
    add $3, %rbx
    
    mov $0, %r15            # variable counter
    
recon_var_loop:
    cmp $7, %r15
    jge recon_next_cell
    
    # Get s0, s1, s2, s3, s4 for variable r15 in cells c-2..c+2
    mov %rbx, %rax
    sub $2, %rax
    imul $56, %rax
    movsd %r15(%r12, %rax), %xmm0   # s0
    
    mov %rbx, %rax
    sub $1, %rax
    imul $56, %rax
    movsd %r15(%r12, %rax), %xmm1   # s1
    
    mov %rbx, %rax
    imul $56, %rax
    movsd %r15(%r12, %rax), %xmm2   # s2
    
    mov %rbx, %rax
    add $1, %rax
    imul $56, %rax
    movsd %r15(%r12, %rax), %xmm3   # s3
    
    mov %rbx, %rax
    add $2, %rax
    imul $56, %rax
    movsd %r15(%r12, %rax), %xmm4   # s4
    
    # Compute smoothness indicators
    # b1 = 13/12 (s0 - 2*s1 + s2)^2 + 1/4 (s0 - 4*s1 + 3*s2)^2
    movsd %xmm0, %xmm5
    movsd $2.0, %xmm6
    mulsd %xmm1, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5             # s0 - 2*s1 + s2
    
    movsd %xmm5, %xmm6
    mulsd %xmm6, %xmm6             # (...)^2
    movsd $13.0/12.0, %xmm7
    mulsd %xmm7, %xmm6
    
    movsd %xmm0, %xmm7
    movsd $4.0, %xmm8
    mulsd %xmm1, %xmm8
    subsd %xmm8, %xmm7
    movsd $3.0, %xmm8
    mulsd %xmm2, %xmm8
    addsd %xmm8, %xmm7             # s0 - 4*s1 + 3*s2
    
    movsd %xmm7, %xmm8
    mulsd %xmm8, %xmm8             # (...)^2
    movsd $0.25, %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm6             # b1
    
    # b2 = 13/12 (s1 - 2*s2 + s3)^2 + 1/4 (s1 - s3)^2
    movsd %xmm1, %xmm5
    movsd $2.0, %xmm7
    mulsd %xmm2, %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm3, %xmm5             # s1 - 2*s2 + s3
    
    movsd %xmm5, %xmm7
    mulsd %xmm7, %xmm7
    movsd $13.0/12.0, %xmm8
    mulsd %xmm8, %xmm7
    
    movsd %xmm1, %xmm8
    subsd %xmm3, %xmm8             # s1 - s3
    movsd %xmm8, %xmm9
    mulsd %xmm9, %xmm9
    movsd $0.25, %xmm10
    mulsd %xmm10, %xmm9
    addsd %xmm9, %xmm7             # b2
    
    # b3 = 13/12 (s2 - 2*s3 + s4)^2 + 1/4 (3*s2 - 4*s3 + s4)^2
    movsd %xmm2, %xmm5
    movsd $2.0, %xmm8
    mulsd %xmm3, %xmm8
    subsd %xmm8, %xmm5
    addsd %xmm4, %xmm5             # s2 - 2*s3 + s4
    
    movsd %xmm5, %xmm8
    mulsd %xmm8, %xmm8
    movsd $13.0/12.0, %xmm9
    mulsd %xmm9, %xmm8
    
    movsd $3.0, %xmm9
    mulsd %xmm2, %xmm9
    movsd $4.0, %xmm10
    mulsd %xmm3, %xmm10
    subsd %xmm10, %xmm9
    addsd %xmm4, %xmm9             # 3*s2 - 4*s3 + s4
    
    movsd %xmm9, %xmm10
    mulsd %xmm10, %xmm10
    movsd $0.25, %xmm11
    mulsd %xmm11, %xmm10
    addsd %xmm10, %xmm8            # b3
    
    # tau = |b1 - b3|
    movsd %xmm6, %xmm5
    subsd %xmm8, %xmm5
    movsd %xmm5, %xmm9
    xorpd %xmm10, %xmm10
    cmpsd $2, %xmm9, %xmm10
    andpd %xmm10, %xmm5
    movsd %xmm6, %xmm9
    subsd %xmm8, %xmm9
    movsd %xmm9, %xmm10
    xorpd %xmm11, %xmm11
    cmpsd $1, %xmm10, %xmm11
    andpd %xmm11, %xmm9
    orpd %xmm9, %xmm5               # tau = abs(b1 - b3)
    
    # c_k = 1 + tau / (b_k + 1e-36)
    movsd $1.0e-36, %xmm9
    
    movsd %xmm6, %xmm10
    addsd %xmm9, %xmm10
    movsd %xmm5, %xmm11
    divsd %xmm10, %xmm11
    movsd $1.0, %xmm10
    addsd %xmm11, %xmm10            # c1
    
    movsd %xmm7, %xmm11
    addsd %xmm9, %xmm11
    movsd %xmm5, %xmm12
    divsd %xmm11, %xmm12
    movsd $1.0, %xmm11
    addsd %xmm12, %xmm11            # c2
    
    movsd %xmm8, %xmm12
    addsd %xmm9, %xmm12
    movsd %xmm5, %xmm13
    divsd %xmm12, %xmm13
    movsd $1.0, %xmm12
    addsd %xmm13, %xmm12            # c3
    
    # Compute right face value
    # right = (2*s0 - 7*s1 + 11*s2)/6 * w1 + (-s1 + 5*s2 + 2*s3)/6 * w2 + (2*s2 + 5*s3 - s4)/6 * w3
    # where w1:w2:w3 = 0.1*c1 : 0.6*c2 : 0.3*c3 (normalized)
    
    movsd $2.0, %xmm13
    mulsd %xmm0, %xmm13
    movsd $7.0, %xmm14
    mulsd %xmm1, %xmm14
    subsd %xmm14, %xmm13
    movsd $11.0, %xmm14
    mulsd %xmm2, %xmm14
    addsd %xmm14, %xmm13
    movsd $6.0, %xmm14
    divsd %xmm14, %xmm13            # (2*s0 - 7*s1 + 11*s2)/6
    
    movsd %xmm1, %xmm14
    negsd %xmm14
    movsd $5.0, %xmm15
    mulsd %xmm2, %xmm15
    addsd %xmm15, %xmm14
    movsd $2.0, %xmm15
    mulsd %xmm3, %xmm15
    addsd %xmm15, %xmm14
    movsd $6.0, %xmm15
    divsd %xmm15, %xmm14            # (-s1 + 5*s2 + 2*s3)/6
    
    # Stack is getting full, need to manage better
    # Store intermediate values
    mov %r14, %rax
    add $1, %rax
    imul $8, %rax
    add %rbp, %rax
    sub $2000, %rax                 # workspace for right values
    
    movsd %xmm13, (%rax)            # store first stencil value
    movsd %xmm14, 8(%rax)           # store second stencil value
    
    # Third stencil value for right
    movsd $2.0, %xmm13
    mulsd %xmm2, %xmm13
    movsd $5.0, %xmm14
    mulsd %xmm3, %xmm14
    addsd %xmm14, %xmm13
    subsd %xmm4, %xmm13
    movsd $6.0, %xmm14
    divsd %xmm14, %xmm13            # (2*s2 + 5*s3 - s4)/6
    movsd %xmm13, 16(%rax)
    
    # Load and normalize weights
    movsd $0.1, %xmm13
    mulsd %xmm10, %xmm13            # 0.1*c1
    movsd $0.6, %xmm14
    mulsd %xmm11, %xmm14            # 0.6*c2
    movsd $0.3, %xmm15
    mulsd %xmm12, %xmm15            # 0.3*c3
    
    # Normalize
    movsd %xmm13, %xmm0
    addsd %xmm14, %xmm0
    addsd %xmm15, %xmm0             # sum
    
    movsd (%rax), %xmm1
    divsd %xmm0, %xmm13
    mulsd %xmm13, %xmm1
    
    movsd 8(%rax), %xmm2
    divsd %xmm0, %xmm14
    mulsd %xmm14, %xmm2
    addsd %xmm2, %xmm1
    
    movsd 16(%rax), %xmm2
    divsd %xmm0, %xmm15
    mulsd %xmm15, %xmm2
    addsd %xmm2, %xmm1             # right reconstruction
    
    # Compute left face value similarly
    movsd %xmm1, %xmm14
    
    movsd %xmm0, %xmm13
    negsd %xmm13
    movsd $5.0, %xmm14
    mulsd %xmm1, %xmm14
    addsd %xmm14, %xmm13
    movsd $2.0, %xmm14
    mulsd %xmm2, %xmm14
    addsd %xmm14, %xmm13
    movsd $6.0, %xmm14
    divsd %xmm14, %xmm13            # (-s0 + 5*s1 + 2*s2)/6
    
    movsd %xmm13, (%rax)
    
    movsd $2.0, %xmm13
    mulsd %xmm1, %xmm13
    movsd $5.0, %xmm14
    mulsd %xmm2, %xmm14
    addsd %xmm14, %xmm13
    subsd %xmm3, %xmm13
    movsd $6.0, %xmm14
    divsd %xmm14, %xmm13            # (2*s1 + 5*s2 - s3)/6
    
    movsd %xmm13, 8(%rax)
    
    movsd $11.0, %xmm13
    mulsd %xmm2, %xmm13
    movsd $7.0, %xmm14
    mulsd %xmm3, %xmm14
    subsd %xmm14, %xmm13
    movsd $2.0, %xmm14
    mulsd %xmm4, %xmm14
    addsd %xmm14, %xmm13
    movsd $6.0, %xmm14
    divsd %xmm14, %xmm13            # (11*s2 - 7*s3 + 2*s4)/6
    
    movsd %xmm13, 16(%rax)
    
    # Recompute weights with different mix (0.3, 0.6, 0.1)
    movsd $0.3, %xmm13
    mulsd %xmm10, %xmm13
    movsd $0.6, %xmm14
    mulsd %xmm11, %xmm14
    movsd $0.1, %xmm15
    mulsd %xmm12, %xmm15
    
    movsd %xmm13, %xmm0
    addsd %xmm14, %xmm0
    addsd %xmm15, %xmm0
    
    movsd (%rax), %xmm1
    divsd %xmm0, %xmm13
    mulsd %xmm13, %xmm1
    
    movsd 8(%rax), %xmm2
    divsd %xmm0, %xmm14
    mulsd %xmm14, %xmm2
    addsd %xmm2, %xmm1
    
    movsd 16(%rax), %xmm2
    divsd %xmm0, %xmm15
    mulsd %xmm15, %xmm2
    addsd %xmm2, %xmm1             # left reconstruction
    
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
    
    # Face f is between cells f-1 and f
    # Get left and right states - for now just zero flux
    
    mov %r12, %rax
    imul $40, %rax
    
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r9, %rax)
    movsd %xmm0, 8(%r9, %rax)
    movsd %xmm0, 16(%r9, %rax)
    movsd %xmm0, 24(%r9, %rax)
    movsd %xmm0, 32(%r9, %rax)
    
    inc %r12
    jmp riemann_loop
    
riemann_done:
    
    # ===== STEP 4: Viscosity =====
    movsd -32(%rbp), %xmm0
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
