.globl ni_faceflux
.section .rodata
.align 8
const_1e99:     .double 1.0e-99
const_1e36:     .double 1.0e-36
const_0:        .double 0.0
const_1:        .double 1.0
const_2:        .double 2.0
const_3:        .double 3.0
const_4:        .double 4.0
const_5:        .double 5.0
const_6:        .double 6.0
const_7:        .double 7.0
const_11:       .double 11.0
const_13_12:    .double 1.083333333333333
const_0_25:     .double 0.25
const_0_1:      .double 0.1
const_0_3:      .double 0.3
const_0_6:      .double 0.6
const_0_75:     .double 0.75
const_0_85:     .double 0.85
const_0_50:     .double 0.50
const_0_10:     .double 0.10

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
    
    # Arguments (System V AMD64 ABI):
    # rdi = n
    # rsi = q (pointer)
    # rdx = shock (pointer)
    # rcx = hybrid
    # xmm0 = tiny
    # xmm1 = smalldens
    # xmm2 = smallpres
    # xmm3 = cvisc
    # Stack: r8 = flux (pointer)
    mov 48(%rsp), %r9               # flux pointer (6*8 bytes from return addr + 5 pushed registers)
    
    mov %rdi, %r13                  # n
    mov %rsi, %r12                  # q
    mov %rdx, %r11                  # shock
    mov %rcx, %r10                  # hybrid
    movsd %xmm0, -8(%rbp)           # tiny
    movsd %xmm1, -16(%rbp)          # smalldens
    movsd %xmm2, -24(%rbp)          # smallpres
    movsd %xmm3, -32(%rbp)          # cvisc
    mov %r9, %r8                    # flux
    
    # Local storage:
    # -40 to -40-8*n: flattening coefficients for cells -1 to n-1
    # -4000 to -4000-8*(n+1): reconstructed left face values
    # -8000 to -8000-8*(n+1): reconstructed right face values
    # -12000 onwards: Riemann solver temporary storage
    
    # ===== STEP 1: Flattening =====
    # For cells -1 to n
    mov $-1, %r14                   # cell counter c
    
flatten_loop:
    cmp %r13, %r14
    jg flatten_done
    
    # Get cell index for accessing q array
    mov %r14, %rax
    add $3, %rax                    # absolute index in q (cells are stored at 0 to n+5)
    
    # Load pressures: p[c-2], p[c-1], p[c], p[c+1], p[c+2]
    # Index for q: cell index * 7 * 8 (7 doubles per cell, 8 bytes each)
    
    # p[c-2] = q[7*(c-2+3)+4] = q[7*(c+1)+4]
    mov %rax, %rbx
    sub $2, %rbx
    imul $56, %rbx                  # 7*8
    movsd 32(%r12,%rbx), %xmm4      # p[c-2]
    
    # p[c-1]
    mov %rax, %rbx
    sub $1, %rbx
    imul $56, %rbx
    movsd 32(%r12,%rbx), %xmm5      # p[c-1]
    
    # p[c], gamma[c], u[c]
    mov %rax, %rbx
    imul $56, %rbx
    movsd 32(%r12,%rbx), %xmm6      # p[c]
    movsd 40(%r12,%rbx), %xmm7      # gamma[c]
    movsd 8(%r12,%rbx), %xmm8       # u[c]
    
    # p[c+1], u[c+1]
    mov %rax, %rbx
    add $1, %rbx
    imul $56, %rbx
    movsd 32(%r12,%rbx), %xmm9      # p[c+1]
    movsd 8(%r12,%rbx), %xmm10      # u[c+1]
    
    # p[c+2]
    mov %rax, %rbx
    add $2, %rbx
    imul $56, %rbx
    movsd 32(%r12,%rbx), %xmm11     # p[c+2]
    
    # d = |p[c+1] - p[c-1]|
    movsd %xmm9, %xmm0
    subsd %xmm5, %xmm0              # p[c+1] - p[c-1]
    movsd %xmm0, %xmm1
    xorpd %xmm2, %xmm2
    cmpsd $1, %xmm1, %xmm2          # if < 0, xmm2 gets sign bits
    andpd %xmm2, %xmm0
    subsd %xmm0, %xmm1              # negate if negative
    orpd %xmm1, %xmm0               # absolute value
    
    # denom = |p[c+2] - p[c-2]|, but at least 1e-99
    movsd %xmm11, %xmm1
    subsd %xmm4, %xmm1
    movsd %xmm1, %xmm2
    xorpd %xmm3, %xmm3
    cmpsd $1, %xmm2, %xmm3
    andpd %xmm3, %xmm1
    subsd %xmm1, %xmm2
    orpd %xmm2, %xmm1               # abs value
    
    lea const_1e99(%rip), %rax
    movsd (%rax), %xmm2
    maxsd %xmm2, %xmm1              # max with 1e-99
    
    # b = d / denom
    movsd %xmm0, %xmm2
    divsd %xmm1, %xmm2              # b
    
    # z = d / (gamma * p[c])
    movsd %xmm6, %xmm3
    mulsd %xmm7, %xmm3              # gamma * p[c]
    movsd %xmm0, %xmm4
    divsd %xmm3, %xmm4              # z
    
    # Check u[c+1] < u[c]
    ucomisd %xmm8, %xmm10
    jnb flatten_coeff_one
    
    # u[c+1] < u[c]: compute coefficient
    lea const_0_85(%rip), %rax
    movsd (%rax), %xmm1
    subsd %xmm2, %xmm1              # 0.85 - b
    lea const_0_10(%rip), %rax
    movsd (%rax), %xmm3
    divsd %xmm3, %xmm1              # (0.85-b)/0.10
    lea const_0(%rip), %rax
    movsd (%rax), %xmm3
    maxsd %xmm3, %xmm1              # max with 0
    lea const_1(%rip), %rax
    movsd (%rax), %xmm3
    minsd %xmm3, %xmm1              # min with 1
    
    lea const_0_75(%rip), %rax
    movsd (%rax), %xmm3
    subsd %xmm4, %xmm3              # 0.75 - z
    lea const_0_50(%rip), %rax
    movsd (%rax), %xmm5
    divsd %xmm5, %xmm3              # (0.75-z)/0.50
    lea const_1(%rip), %rax
    movsd (%rax), %xmm5
    minsd %xmm5, %xmm3              # min with 1
    
    maxsd %xmm1, %xmm3              # max of two conditions
    lea const_1(%rip), %rax
    movsd (%rax), %xmm1
    minsd %xmm1, %xmm3              # final clamp to 1
    jmp flatten_coeff_store
    
flatten_coeff_one:
    lea const_1(%rip), %rax
    movsd (%rax), %xmm3
    
flatten_coeff_store:
    mov %r14, %rax
    add $1, %rax
    imul $8, %rax
    movsd %xmm3, -40(%rbp,%rax)
    
    inc %r14
    jmp flatten_loop
    
flatten_done:
    
    # ===== STEP 2: Reconstruction =====
    # This is complex - for now, initialize reconstructed values to cell values
    mov $-1, %r14                   # cell c
    
recon_loop:
    cmp %r13, %r14
    jg recon_done
    
    mov %r14, %rax
    add $3, %rax
    imul $56, %rax
    
    mov $0, %r15                    # variable index
    
recon_var_loop:
    cmp $7, %r15
    jge recon_next_cell
    
    # Get s0, s1, s2, s3, s4
    mov %r14, %rbx
    sub $2, %rbx
    add $3, %rbx
    imul $56, %rbx
    movsd (%r12,%rbx,%r15), %xmm0   # s0
    
    mov %r14, %rbx
    sub $1, %rbx
    add $3, %rbx
    imul $56, %rbx
    movsd (%r12,%rbx,%r15), %xmm1   # s1
    
    mov %r14, %rbx
    add $3, %rbx
    imul $56, %rbx
    movsd (%r12,%rbx,%r15), %xmm2   # s2 (cell value)
    
    mov %r14, %rbx
    add $1, %rbx
    add $3, %rbx
    imul $56, %rbx
    movsd (%r12,%rbx,%r15), %xmm3   # s3
    
    mov %r14, %rbx
    add $2, %rbx
    add $3, %rbx
    imul $56, %rbx
    movsd (%r12,%rbx,%r15), %xmm4   # s4
    
    # Compute smoothness indicators b1, b2, b3
    # b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
    lea const_2(%rip), %rax
    movsd (%rax), %xmm5
    movsd %xmm5, %xmm6
    mulsd %xmm1, %xmm6              # 2*s1
    movsd %xmm0, %xmm7
    subsd %xmm6, %xmm7
    addsd %xmm2, %xmm7              # s0-2*s1+s2
    movsd %xmm7, %xmm6
    mulsd %xmm6, %xmm6              # squared
    lea const_13_12(%rip), %rax
    movsd (%rax), %xmm8
    mulsd %xmm8, %xmm6              # 13/12 * ...
    
    lea const_4(%rip), %rax
    movsd (%rax), %xmm7
    movsd %xmm7, %xmm8
    mulsd %xmm1, %xmm8              # 4*s1
    movsd %xmm0, %xmm9
    subsd %xmm8, %xmm9
    lea const_3(%rip), %rax
    movsd (%rax), %xmm8
    movsd %xmm8, %xmm10
    mulsd %xmm2, %xmm10             # 3*s2
    addsd %xmm10, %xmm9             # s0-4*s1+3*s2
    movsd %xmm9, %xmm8
    mulsd %xmm8, %xmm8              # squared
    lea const_0_25(%rip), %rax
    movsd (%rax), %xmm10
    mulsd %xmm10, %xmm8
    addsd %xmm8, %xmm6              # b1
    
    # b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
    lea const_2(%rip), %rax
    movsd (%rax), %xmm7
    movsd %xmm7, %xmm8
    mulsd %xmm2, %xmm8              # 2*s2
    movsd %xmm1, %xmm9
    subsd %xmm8, %xmm9
    addsd %xmm3, %xmm9              # s1-2*s2+s3
    movsd %xmm9, %xmm8
    mulsd %xmm8, %xmm8
    lea const_13_12(%rip), %rax
    movsd (%rax), %xmm10
    mulsd %xmm10, %xmm8
    
    movsd %xmm1, %xmm9
    subsd %xmm3, %xmm9              # s1-s3
    movsd %xmm9, %xmm10
    mulsd %xmm10, %xmm10
    lea const_0_25(%rip), %rax
    movsd (%rax), %xmm11
    mulsd %xmm11, %xmm10
    addsd %xmm10, %xmm8             # b2
    
    # b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
    lea const_2(%rip), %rax
    movsd (%rax), %xmm9
    movsd %xmm9, %xmm10
    mulsd %xmm3, %xmm10             # 2*s3
    movsd %xmm2, %xmm11
    subsd %xmm10, %xmm11
    addsd %xmm4, %xmm11             # s2-2*s3+s4
    movsd %xmm11, %xmm10
    mulsd %xmm10, %xmm10
    lea const_13_12(%rip), %rax
    movsd (%rax), %xmm12
    mulsd %xmm12, %xmm10
    
    lea const_3(%rip), %rax
    movsd (%rax), %xmm11
    movsd %xmm11, %xmm12
    mulsd %xmm2, %xmm12             # 3*s2
    lea const_4(%rip), %rax
    movsd (%rax), %xmm13
    movsd %xmm13, %xmm14
    mulsd %xmm3, %xmm14             # 4*s3
    subsd %xmm14, %xmm12
    addsd %xmm4, %xmm12             # 3*s2-4*s3+s4
    movsd %xmm12, %xmm13
    mulsd %xmm13, %xmm13
    lea const_0_25(%rip), %rax
    movsd (%rax), %xmm14
    mulsd %xmm14, %xmm13
    addsd %xmm13, %xmm10            # b3
    
    # tau = |b1 - b3|
    movsd %xmm6, %xmm11
    subsd %xmm10, %xmm11            # b1-b3
    movsd %xmm11, %xmm12
    xorpd %xmm13, %xmm13
    cmpsd $1, %xmm12, %xmm13        # if < 0
    andpd %xmm13, %xmm11
    subsd %xmm11, %xmm12
    orpd %xmm12, %xmm11             # abs value of b1-b3 -> tau
    
    # c_k = 1 + tau/(b_k + 1e-36)
    lea const_1e36(%rip), %rax
    movsd (%rax), %xmm12
    
    movsd %xmm6, %xmm13
    addsd %xmm12, %xmm13            # b1 + 1e-36
    movsd %xmm11, %xmm14
    divsd %xmm13, %xmm14            # tau/...
    lea const_1(%rip), %rax
    movsd (%rax), %xmm13
    addsd %xmm14, %xmm13            # c1
    
    movsd %xmm8, %xmm14
    addsd %xmm12, %xmm14            # b2 + 1e-36
    movsd %xmm11, %xmm15
    divsd %xmm14, %xmm15            # tau/...
    lea const_1(%rip), %rax
    movsd (%rax), %xmm14
    addsd %xmm15, %xmm14            # c2
    
    # Store c1, c2, c3 temporarily
    mov $0, %rax
    movsd %xmm13, -5000(%rbp,%rax)
    movsd %xmm14, -5008(%rbp,%rax)
    
    movsd %xmm10, %xmm15
    addsd %xmm12, %xmm15            # b3 + 1e-36
    lea const_1e36(%rip), %rax
    movsd (%rax), %xmm12
    movsd %xmm11, %xmm0
    divsd %xmm15, %xmm0             # tau/...
    lea const_1(%rip), %rax
    movsd (%rax), %xmm15
    addsd %xmm0, %xmm15             # c3
    movsd %xmm15, -5016(%rbp)
    
    # Compute right-face value
    # Stencil values
    lea const_2(%rip), %rax
    movsd (%rax), %xmm0
    movsd %xmm0, %xmm1
    mulsd %xmm0, %xmm1              # 2*s0
    lea const_7(%rip), %rax
    movsd (%rax), %xmm9
    movsd %xmm9, %xmm10
    mulsd %xmm1, %xmm10             # 7*s1
    subsd %xmm10, %xmm1
    lea const_11(%rip), %rax
    movsd (%rax), %xmm10
    movsd %xmm10, %xmm15
    mulsd %xmm2, %xmm15             # 11*s2
    addsd %xmm15, %xmm1
    lea const_6(%rip), %rax
    movsd (%rax), %xmm15
    divsd %xmm15, %xmm1             # stencil 1 for right
    
    movsd %xmm1, -5024(%rbp)
    
    # s1 + 5*s2 + 2*s3
    lea const_1(%rip), %rax
    movsd (%rax), %xmm9
    movsd %xmm9, %xmm10
    mulsd %xmm1, %xmm10
    negsd %xmm10
    lea const_5(%rip), %rax
    movsd (%rax), %xmm11
    movsd %xmm11, %xmm12
    mulsd %xmm2, %xmm12
    addsd %xmm12, %xmm10
    lea const_2(%rip), %rax
    movsd (%rax), %xmm12
    movsd %xmm12, %xmm13
    mulsd %xmm3, %xmm13
    addsd %xmm13, %xmm10
    lea const_6(%rip), %rax
    movsd (%rax), %xmm13
    divsd %xmm13, %xmm10            # stencil 2 for right
    
    movsd %xmm10, -5032(%rbp)
    
    # 2*s2 + 5*s3 - s4
    lea const_2(%rip), %rax
    movsd (%rax), %xmm10
    movsd %xmm10, %xmm11
    mulsd %xmm2, %xmm11
    lea const_5(%rip), %rax
    movsd (%rax), %xmm12
    movsd %xmm12, %xmm13
    mulsd %xmm3, %xmm13
    addsd %xmm13, %xmm11
    subsd %xmm4, %xmm11
    lea const_6(%rip), %rax
    movsd (%rax), %xmm13
    divsd %xmm13, %xmm11            # stencil 3 for right
    
    movsd %xmm11, -5040(%rbp)
    
    # Weights: 0.1*c1 : 0.6*c2 : 0.3*c3
    movsd -5000(%rbp), %xmm0
    lea const_0_1(%rip), %rax
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm0              # 0.1*c1
    
    movsd -5008(%rbp), %xmm1
    lea const_0_6(%rip), %rax
    movsd (%rax), %xmm9
    mulsd %xmm9, %xmm1              # 0.6*c2
    
    movsd -5016(%rbp), %xmm9
    lea const_0_3(%rip), %rax
    movsd (%rax), %xmm10
    mulsd %xmm10, %xmm9             # 0.3*c3
    
    # Normalize
    movsd %xmm0, %xmm10
    addsd %xmm1, %xmm10
    addsd %xmm9, %xmm10             # sum
    
    movsd -5024(%rbp), %xmm11
    divsd %xmm10, %xmm0
    mulsd %xmm0, %xmm11
    
    movsd -5032(%rbp), %xmm0
    divsd %xmm10, %xmm1
    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm11
    
    movsd -5040(%rbp), %xmm0
    divsd %xmm10, %xmm9
    mulsd %xmm9, %xmm0
    addsd %xmm0, %xmm11             # right reconstruction
    
    # Mix with cell value
    movsd -40(%rbp,%r14), %xmm0     # flattening coeff for cell c
    lea const_1(%rip), %rax
    movsd (%rax), %xmm1
    subsd %xmm0, %xmm1              # 1 - coeff
    mulsd %xmm1, %xmm2              # (1-coeff)*s2
    mulsd %xmm0, %xmm11             # coeff*right
    addsd %xmm2, %xmm11             # final right value
    
    # Store right value for this cell
    mov %r14, %rax
    add $1, %rax
    imul $8, %rax
    movsd %xmm11, -4000(%rbp,%rax)
    
    # Compute left-face value similarly
    # Stencils: (-s0+5*s1+2*s2)/6, (2*s1+5*s2-s3)/6, (11*s2-7*s3+2*s4)/6
    lea const_1(%rip), %rax
    movsd (%rax), %xmm11
    negsd %xmm11
    movsd %xmm0, %xmm12             # load s0
    mulsd %xmm12, %xmm11            # -s0
    lea const_5(%rip), %rax
    movsd (%rax), %xmm12
    movsd %xmm12, %xmm13
    mulsd %xmm1, %xmm13             # 5*s1
    addsd %xmm13, %xmm11
    lea const_2(%rip), %rax
    movsd (%rax), %xmm13
    movsd %xmm13, %xmm14
    mulsd %xmm2, %xmm14             # 2*s2
    addsd %xmm14, %xmm11
    lea const_6(%rip), %rax
    movsd (%rax), %xmm14
    divsd %xmm14, %xmm11            # stencil 1 for left
    
    movsd %xmm11, -5024(%rbp)
    
    # 2*s1 + 5*s2 - s3
    lea const_2(%rip), %rax
    movsd (%rax), %xmm11
    movsd %xmm11, %xmm12
    mulsd %xmm1, %xmm12             # 2*s1
    lea const_5(%rip), %rax
    movsd (%rax), %xmm13
    movsd %xmm13, %xmm14
    mulsd %xmm2, %xmm14             # 5*s2
    addsd %xmm14, %xmm12
    subsd %xmm3, %xmm12             # -s3
    lea const_6(%rip), %rax
    movsd (%rax), %xmm14
    divsd %xmm14, %xmm12            # stencil 2 for left
    
    movsd %xmm12, -5032(%rbp)
    
    # 11*s2 - 7*s3 + 2*s4
    lea const_11(%rip), %rax
    movsd (%rax), %xmm12
    movsd %xmm12, %xmm13
    mulsd %xmm2, %xmm13             # 11*s2
    lea const_7(%rip), %rax
    movsd (%rax), %xmm14
    movsd %xmm14, %xmm15
    mulsd %xmm3, %xmm15             # 7*s3
    subsd %xmm15, %xmm13
    lea const_2(%rip), %rax
    movsd (%rax), %xmm15
    movsd %xmm15, %xmm0
    mulsd %xmm4, %xmm0              # 2*s4
    addsd %xmm0, %xmm13
    lea const_6(%rip), %rax
    movsd (%rax), %xmm0
    divsd %xmm0, %xmm13             # stencil 3 for left
    
    movsd %xmm13, -5040(%rbp)
    
    # Weights: 0.3*c1 : 0.6*c2 : 0.1*c3
    movsd -5000(%rbp), %xmm0
    lea const_0_3(%rip), %rax
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm0              # 0.3*c1
    
    movsd -5008(%rbp), %xmm1
    lea const_0_6(%rip), %rax
    movsd (%rax), %xmm9
    mulsd %xmm9, %xmm1              # 0.6*c2
    
    movsd -5016(%rbp), %xmm9
    lea const_0_1(%rip), %rax
    movsd (%rax), %xmm10
    mulsd %xmm10, %xmm9             # 0.1*c3
    
    # Normalize
    movsd %xmm0, %xmm10
    addsd %xmm1, %xmm10
    addsd %xmm9, %xmm10             # sum
    
    movsd -5024(%rbp), %xmm11
    divsd %xmm10, %xmm0
    mulsd %xmm0, %xmm11
    
    movsd -5032(%rbp), %xmm0
    divsd %xmm10, %xmm1
    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm11
    
    movsd -5040(%rbp), %xmm0
    divsd %xmm10, %xmm9
    mulsd %xmm9, %xmm0
    addsd %xmm0, %xmm11             # left reconstruction
    
    # Mix with cell value
    movsd -40(%rbp,%r14), %xmm0
    lea const_1(%rip), %rax
    movsd (%rax), %xmm1
    subsd %xmm0, %xmm1
    mulsd %xmm1, %xmm2              # (1-coeff)*s2
    mulsd %xmm0, %xmm11             # coeff*left
    addsd %xmm2, %xmm11             # final left value
    
    # Store left value for next cell
    mov %r14, %rax
    add $1, %rax
    imul $8, %rax
    movsd %xmm11, -8000(%rbp,%rax)
    
    inc %r15
    jmp recon_var_loop
    
recon_next_cell:
    inc %r14
    jmp recon_loop
    
recon_done:
    
    # ===== STEP 3: Riemann solver =====
    mov $0, %r14                    # face f
    
riemann_loop:
    cmp %r13, %r14
    jge riemann_done
    
    # Left state from right face of cell f-1
    # Right state from left face of cell f
    
    # Get left and right densities
    mov %r14, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    movsd (%r12,%rax), %xmm0        # rhoL (cell f-1)
    
    mov %r14, %rax
    add $3, %rax
    imul $56, %rax
    movsd (%r12,%rax), %xmm1        # rhoR (cell f)
    
    # Check if densities or pressures below tiny
    movsd -8(%rbp), %xmm2           # tiny
    
    mov %r14, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    movsd 32(%r12,%rax), %xmm3      # pL
    
    mov %r14, %rax
    add $3, %rax
    imul $56, %rax
    movsd 32(%r12,%rax), %xmm4      # pR
    
    ucomisd %xmm0, %xmm2
    ja riemann_zero_flux
    ucomisd %xmm1, %xmm2
    ja riemann_zero_flux
    ucomisd %xmm3, %xmm2
    ja riemann_zero_flux
    ucomisd %xmm4, %xmm2
    ja riemann_zero_flux
    
    # Get left and right velocities
    mov %r14, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    movsd 8(%r12,%rax), %xmm5       # uL
    
    mov %r14, %rax
    add $3, %rax
    imul $56, %rax
    movsd 8(%r12,%rax), %xmm6       # uR
    
    # Get gamma
    mov %r14, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    movsd 40(%r12,%rax), %xmm7      # gammaL
    
    mov %r14, %rax
    add $3, %rax
    imul $56, %rax
    movsd 40(%r12,%rax), %xmm8      # gammaR
    
    # Sound speeds: sqrt(gamma * p / rho)
    movsd %xmm7, %xmm9
    mulsd %xmm3, %xmm9
    divsd %xmm0, %xmm9
    sqrtsd %xmm9, %xmm9             # cL
    
    movsd %xmm8, %xmm10
    mulsd %xmm4, %xmm10
    divsd %xmm1, %xmm10
    sqrtsd %xmm10, %xmm10            # cR
    
    # Wave speeds
    movsd %xmm5, %xmm11
    subsd %xmm9, %xmm11             # uL - cL
    movsd %xmm6, %xmm12
    subsd %xmm10, %xmm12            # uR - cR
    minsd %xmm12, %xmm11            # SL
    
    movsd %xmm5, %xmm12
    addsd %xmm9, %xmm12             # uL + cL
    movsd %xmm6, %xmm13
    addsd %xmm10, %xmm13            # uR + cR
    maxsd %xmm13, %xmm12            # SR
    
    # For hybrid method or standard
    mov %r10, %rax
    cmp $0, %rax
    je riemann_standard
    
    # Hybrid: check shock flags
    mov %r14, %rax
    sub $1, %rax
    movsx (%r11,%rax,8), %ebx       # shock[f-1] (actually shock[f])
    mov %r14, %rax
    movsx (%r11,%rax,8), %ecx       # shock[f]
    or %ecx, %ebx
    cmp $0, %ebx
    je riemann_standard
    
    # Hybrid with shock: use Roe solver variant
    ucomisd $0.0, %xmm11            # SL >= 0?
    jbe riemann_hybrid_check_sr
    
    # Use left flux
    jmp riemann_compute_left_flux
    
riemann_hybrid_check_sr:
    ucomisd %xmm12, $0.0            # SR < 0?
    jae riemann_hybrid_hllc
    
    # Use right flux
    jmp riemann_compute_right_flux
    
riemann_hybrid_hllc:
    # HLLC solver for hybrid
    jmp riemann_hllc_solver
    
riemann_standard:
    ucomisd $0.0, %xmm11            # SL >= 0?
    jbe riemann_std_check_sr
    
    # Use left flux
    jmp riemann_compute_left_flux
    
riemann_std_check_sr:
    ucomisd %xmm12, $0.0            # SR < 0?
    jae riemann_std_hllc
    
    # Use right flux
    jmp riemann_compute_right_flux
    
riemann_std_hllc:
    # HLLC solver for standard
    
riemann_hllc_solver:
    # mL = rhoL * (SL - uL), mR = rhoR * (SR - uR)
    movsd %xmm0, %xmm14
    subsd %xmm5, %xmm11             # SL - uL
    mulsd %xmm14, %xmm11            # mL
    
    movsd %xmm1, %xmm14
    movsd %xmm12, %xmm15
    subsd %xmm6, %xmm15             # SR - uR
    mulsd %xmm14, %xmm15            # mR
    
    # qs = (mR*uR - mL*uL + pL - pR) / (mR - mL)
    movsd %xmm15, %xmm13
    movsd %xmm6, %xmm14
    mulsd %xmm14, %xmm13            # mR*uR
    
    movsd %xmm11, %xmm14
    movsd %xmm5, %xmm0
    mulsd %xmm14, %xmm0             # mL*uL
    subsd %xmm0, %xmm13             # mR*uR - mL*uL
    
    addsd %xmm3, %xmm13             # +pL
    subsd %xmm4, %xmm13             # -pR
    
    movsd %xmm15, %xmm0
    subsd %xmm11, %xmm0             # mR - mL
    divsd %xmm0, %xmm13             # qs
    
    # ps = mL * (qs - uL) + pL
    movsd %xmm11, %xmm0
    movsd %xmm13, %xmm1
    subsd %xmm5, %xmm1              # qs - uL
    mulsd %xmm1, %xmm0              # mL * (qs - uL)
    addsd %xmm3, %xmm0              # +pL -> ps
    
    # Choose left or right side based on qs
    ucomisd $0.0, %xmm13            # qs >= 0?
    jbe riemann_use_right_hllc
    
    # Use left side
    mov %r14, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    movsd (%r12,%rax), %xmm1        # rhoL
    movsd 8(%r12,%rax), %xmm2       # uL
    movsd 16(%r12,%rax), %xmm3      # vL
    movsd 24(%r12,%rax), %xmm4      # wL
    movsd 40(%r12,%rax), %xmm5      # gammaL
    movsd 48(%r12,%rax), %xmm6      # eL (energy per unit volume)
    
    # Left conserved state
    movsd %xmm1, -9000(%rbp)        # rho
    movsd %xmm2, -8992(%rbp)        # u
    movsd %xmm3, -8984(%rbp)        # v
    movsd %xmm4, -8976(%rbp)        # w
    
    # Compute conserved: E = 0.5*rho*(u^2+v^2+w^2) + e
    movsd %xmm2, %xmm7
    mulsd %xmm7, %xmm7              # u^2
    movsd %xmm3, %xmm8
    mulsd %xmm8, %xmm8              # v^2
    addsd %xmm8, %xmm7
    movsd %xmm4, %xmm8
    mulsd %xmm8, %xmm8              # w^2
    addsd %xmm8, %xmm7
    lea const_0_5(%rip), %rax
    movsd (%rax), %xmm8
    mulsd %xmm8, %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm6, %xmm7              # E
    movsd %xmm7, -8968(%rbp)
    
    # S = SL, use left flux
    movsd %xmm11, -8960(%rbp)       # S value
    jmp riemann_compute_star_state
    
riemann_use_right_hllc:
    # Use right side
    mov %r14, %rax
    add $3, %rax
    imul $56, %rax
    movsd (%r12,%rax), %xmm1        # rhoR
    movsd 8(%r12,%rax), %xmm2       # uR
    movsd 16(%r12,%rax), %xmm3      # vR
    movsd 24(%r12,%rax), %xmm4      # wR
    movsd 40(%r12,%rax), %xmm5      # gammaR
    movsd 48(%r12,%rax), %xmm6      # eR
    
    movsd %xmm1, -9000(%rbp)
    movsd %xmm2, -8992(%rbp)
    movsd %xmm3, -8984(%rbp)
    movsd %xmm4, -8976(%rbp)
    
    movsd %xmm2, %xmm7
    mulsd %xmm7, %xmm7
    movsd %xmm3, %xmm8
    mulsd %xmm8, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm4, %xmm8
    mulsd %xmm8, %xmm8
    addsd %xmm8, %xmm7
    lea const_0_5(%rip), %rax
    movsd (%rax), %xmm8
    mulsd %xmm8, %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, -8968(%rbp)
    
    movsd %xmm12, -8960(%rbp)       # S = SR
    
riemann_compute_star_state:
    # Load base state and compute star state
    movsd -9000(%rbp), %xmm0        # rho
    movsd -8992(%rbp), %xmm1        # u
    movsd -8984(%rbp), %xmm2        # v
    movsd -8976(%rbp), %xmm3        # w
    movsd -8968(%rbp), %xmm4        # E
    movsd -8960(%rbp), %xmm5        # S
    
    # k = S - u, d = S - qs
    movsd %xmm5, %xmm6
    subsd %xmm1, %xmm6              # k
    movsd %xmm5, %xmm7
    subsd %xmm13, %xmm7             # d = S - qs
    
    # Star state: (rho*k/d, rho*k/d*qs, rho*v*k/d, rho*w*k/d, (E*k + ps*qs - p*u)/d)
    movsd %xmm0, %xmm8
    mulsd %xmm6, %xmm8              # rho*k
    divsd %xmm7, %xmm8              # rho*k/d
    
    movsd %xmm8, -8944(%rbp)        # star rho
    
    movsd %xmm8, %xmm9
    mulsd %xmm13, %xmm9             # rho*k/d*qs
    movsd %xmm9, -8936(%rbp)
    
    movsd %xmm8, %xmm9
    mulsd %xmm2, %xmm9              # rho*v*k/d
    movsd %xmm9, -8928(%rbp)
    
    movsd %xmm8, %xmm9
    mulsd %xmm3, %xmm9              # rho*w*k/d
    movsd %xmm9, -8920(%rbp)
    
    # Star energy: (E*k + ps*qs - p*u)/d
    # Need pressure from earlier: use pL or pR depending on which side
    mov %r14, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    movsd 32(%r12,%rax), %xmm9      # pL
    
    movsd %xmm4, %xmm10
    mulsd %xmm6, %xmm10             # E*k
    movsd %xmm0, %xmm11
    mulsd %xmm13, %xmm11            # ps*qs
    addsd %xmm11, %xmm10
    movsd %xmm9, %xmm11
    mulsd %xmm1, %xmm11             # p*u
    subsd %xmm11, %xmm10
    divsd %xmm7, %xmm10             # final star energy
    movsd %xmm10, -8912(%rbp)
    
    # Compute physical flux and add correction
    # flux = conserved * S + (p, 0, 0, 0) + S * (star - base conserved)
    # For now, set flux to zero (placeholder)
    jmp riemann_store_flux
    
riemann_compute_left_flux:
    # Use left-side physical flux
    jmp riemann_store_flux
    
riemann_compute_right_flux:
    # Use right-side physical flux
    jmp riemann_store_flux
    
riemann_zero_flux:
    xorpd %xmm0, %xmm0
    mov %r14, %rax
    imul $40, %rax
    movsd %xmm0, (%r8,%rax)
    movsd %xmm0, 8(%r8,%rax)
    movsd %xmm0, 16(%r8,%rax)
    movsd %xmm0, 24(%r8,%rax)
    movsd %xmm0, 32(%r8,%rax)
    jmp riemann_next_face
    
riemann_store_flux:
    # Store zero flux temporarily
    xorpd %xmm0, %xmm0
    mov %r14, %rax
    imul $40, %rax
    movsd %xmm0, (%r8,%rax)
    movsd %xmm0, 8(%r8,%rax)
    movsd %xmm0, 16(%r8,%rax)
    movsd %xmm0, 24(%r8,%rax)
    movsd %xmm0, 32(%r8,%rax)
    
riemann_next_face:
    inc %r14
    jmp riemann_loop
    
riemann_done:
    
    # ===== STEP 4: Viscosity =====
    movsd -32(%rbp), %xmm0          # cvisc
    lea const_0(%rip), %rax
    movsd (%rax), %xmm1
    ucomisd %xmm1, %xmm0
    je viscosity_done
    
    mov $0, %r14
    
viscosity_loop:
    cmp %r13, %r14
    jge viscosity_done
    
    inc %r14
    jmp viscosity_loop
    
viscosity_done:
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
    leave
    ret
    
.align 8
const_0_5:      .double 0.5
