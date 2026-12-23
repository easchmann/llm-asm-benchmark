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
    
    # Allocate reconstructed states: flat[n+2], left_state[n+1][7], right_state[n+1][7]
    # flat: -200(%rbp) to -200-8*(n+2)
    # left_state: -800(%rbp) to -800-56*(n+1)
    # right_state: -1400(%rbp) to -1400-56*(n+1)
    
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
    movsd 8(%rsi, %rax), %xmm_u_c2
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
    andpd (.signmask - . + . + .), %xmm0
    
    # denom = |p[c+2] - p[c-2]|, min 1e-99
    movsd %xmm11, %xmm1
    subsd %xmm4, %xmm1
    andpd (.signmask - . + . + .), %xmm1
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
    mov $-1, %r14
    
recon_loop:
    cmp %r13, %r14
    jg recon_done
    
    mov -16(%rbp), %rsi
    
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
    
    movsd (%rax, %rbx), %xmm0   # s0
    movsd 56(%rax, %rbx), %xmm1 # s1
    movsd 112(%rax, %rbx), %xmm2 # s2
    movsd 168(%rax, %rbx), %xmm3 # s3
    movsd 224(%rax, %rbx), %xmm4 # s4
    
    # b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
    movsd %xmm0, %xmm5
    mulsd .c2(%rip), %xmm5
    subsd %xmm1, %xmm5
    subsd %xmm1, %xmm5
    addsd %xmm2, %xmm5
    # Now xmm5 = s0 - 2*s1 + s2
    
    movsd %xmm5, %xmm6
    mulsd %xmm6, %xmm6      # (s0 - 2*s1 + s2)^2
    mulsd .c1312(%rip), %xmm6
    
    movsd %xmm0, %xmm7
    mulsd .c4(%rip), %xmm7
    subsd %xmm1, %xmm7
    subsd %xmm1, %xmm7
    subsd %xmm1, %xmm7
    subsd %xmm1, %xmm7
    addsd %xmm2, %xmm7
    addsd %xmm2, %xmm7
    addsd %xmm2, %xmm7
    # Now xmm7 = s0 - 4*s1 + 3*s2
    
    movsd %xmm7, %xmm8
    mulsd %xmm8, %xmm8      # (s0 - 4*s1 + 3*s2)^2
    mulsd .c025(%rip), %xmm8
    addsd %xmm8, %xmm6      # b1
    
    # b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
    movsd %xmm1, %xmm7
    mulsd .c2(%rip), %xmm7
    subsd %xmm2, %xmm7
    subsd %xmm2, %xmm7
    addsd %xmm3, %xmm7
    # Now xmm7 = s1 - 2*s2 + s3
    
    movsd %xmm7, %xmm8
    mulsd %xmm8, %xmm8      # (s1 - 2*s2 + s3)^2
    mulsd .c1312(%rip), %xmm8
    
    movsd %xmm1, %xmm9
    subsd %xmm3, %xmm9      # s1 - s3
    movsd %xmm9, %xmm10
    mulsd %xmm10, %xmm10    # (s1 - s3)^2
    mulsd .c025(%rip), %xmm10
    addsd %xmm10, %xmm8     # b2
    
    # b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
    movsd %xmm2, %xmm9
    mulsd .c2(%rip), %xmm9
    subsd %xmm3, %xmm9
    subsd %xmm3, %xmm9
    addsd %xmm4, %xmm9
    # Now xmm9 = s2 - 2*s3 + s4
    
    movsd %xmm9, %xmm10
    mulsd %xmm10, %xmm10    # (s2 - 2*s3 + s4)^2
    mulsd .c1312(%rip), %xmm10
    
    movsd %xmm2, %xmm11
    mulsd .c3(%rip), %xmm11
    mulsd .c4(%rip), %xmm3
    addsd %xmm4, %xmm11
    subsd %xmm3, %xmm11
    # Now xmm11 = 3*s2 - 4*s3 + s4
    
    movsd %xmm11, %xmm12
    mulsd %xmm12, %xmm12    # (3*s2 - 4*s3 + s4)^2
    mulsd .c025(%rip), %xmm12
    addsd %xmm12, %xmm10    # b3
    
    # tau = |b1 - b3|
    movsd %xmm6, %xmm12
    subsd %xmm10, %xmm12
    andpd (.signmask - . + . + .), %xmm12
    
    # c1 = 1 + tau/(b1 + eps), c2 = 1 + tau/(b2 + eps), c3 = 1 + tau/(b3 + eps)
    movsd .tiny2(%rip), %xmm13
    
    movsd %xmm6, %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm12, %xmm11
    divsd %xmm14, %xmm11
    addsd .c100(%rip), %xmm11
    # xmm11 = c1
    
    movsd %xmm8, %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm12, %xmm9
    divsd %xmm14, %xmm9
    addsd .c100(%rip), %xmm9
    # xmm9 = c2
    
    movsd %xmm10, %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm12, %xmm7
    divsd %xmm14, %xmm7
    addsd .c100(%rip), %xmm7
    # xmm7 = c3
    
    # Right stencil values
    # r0 = (2*s0 - 7*s1 + 11*s2)/6
    movsd %xmm0, %xmm12
    mulsd .c2(%rip), %xmm12
    movsd %xmm1, %xmm13
    mulsd .c7(%rip), %xmm13
    subsd %xmm13, %xmm12
    movsd %xmm2, %xmm13
    mulsd .c11(%rip), %xmm13
    addsd %xmm13, %xmm12
    divsd .c6(%rip), %xmm12
    # xmm12 = r0
    
    # r1 = (-s1 + 5*s2 + 2*s3)/6
    movsd %xmm1, %xmm13
    xorpd .signmask_single(%rip), %xmm13
    movsd %xmm2, %xmm14
    mulsd .c5(%rip), %xmm14
    addsd %xmm14, %xmm13
    movsd %xmm3, %xmm14
    mulsd .c2(%rip), %xmm14
    addsd %xmm14, %xmm13
    divsd .c6(%rip), %xmm13
    # xmm13 = r1
    
    # r2 = (2*s2 + 5*s3 - s4)/6
    movsd %xmm2, %xmm14
    mulsd .c2(%rip), %xmm14
    movsd %xmm3, %xmm4_save
    mulsd .c5(%rip), %xmm4_save
    addsd %xmm4_save, %xmm14
    subsd %xmm4, %xmm14
    divsd .c6(%rip), %xmm14
    # xmm14 = r2
    
    # Right = (0.1*c1*r0 + 0.6*c2*r1 + 0.3*c3*r2) / (0.1*c1 + 0.6*c2 + 0.3*c3)
    movsd .c01(%rip), %xmm4_save
    mulsd %xmm11, %xmm4_save    # 0.1*c1
    movsd .c06(%rip), %xmm5
    mulsd %xmm9, %xmm5          # 0.6*c2
    addsd %xmm5, %xmm4_save
    movsd .c03(%rip), %xmm5
    mulsd %xmm7, %xmm5          # 0.3*c3
    addsd %xmm5, %xmm4_save     # weight sum
    
    movsd .c01(%rip), %xmm5
    mulsd %xmm11, %xmm5
    mulsd %xmm12, %xmm5         # 0.1*c1*r0
    movsd .c06(%rip), %xmm6
    mulsd %xmm9, %xmm6
    mulsd %xmm13, %xmm6         # 0.6*c2*r1
    addsd %xmm6, %xmm5
    movsd .c03(%rip), %xmm6
    mulsd %xmm7, %xmm6
    mulsd %xmm14, %xmm6         # 0.3*c3*r2
    addsd %xmm6, %xmm5          # numerator
    
    divsd %xmm4_save, %xmm5     # right value
    
    # Left stencil values
    # l0 = (-s0 + 5*s1 + 2*s2)/6
    movsd %xmm0, %xmm6
    xorpd .signmask_single(%rip), %xmm6
    movsd %xmm1, %xmm4_save
    mulsd .c5(%rip), %xmm4_save
    addsd %xmm4_save, %xmm6
    movsd %xmm2, %xmm4_save
    mulsd .c2(%rip), %xmm4_save
    addsd %xmm4_save, %xmm6
    divsd .c6(%rip), %xmm6
    # xmm6 = l0
    
    # l1 = (2*s1 + 5*s2 - s3)/6
    movsd %xmm1, %xmm4_save
    mulsd .c2(%rip), %xmm4_save
    movsd %xmm2, %xmm10
    mulsd .c5(%rip), %xmm10
    addsd %xmm10, %xmm4_save
    movsd %xmm3, %xmm10
    subsd %xmm10, %xmm4_save
    divsd .c6(%rip), %xmm4_save
    # xmm4_save = l1 (stored in temp, will use xmm10 next)
    
    # l2 = (11*s2 - 7*s3 + 2*s4)/6
    movsd %xmm2, %xmm10
    mulsd .c11(%rip), %xmm10
    movsd %xmm3, %xmm8
    mulsd .c7(%rip), %xmm8
    subsd %xmm8, %xmm10
    movsd %xmm4, %xmm8
    mulsd .c2(%rip), %xmm8
    addsd %xmm8, %xmm10
    divsd .c6(%rip), %xmm10
    # xmm10 = l2
    
    # Left = (0.3*c1*l0 + 0.6*c2*l1 + 0.1*c3*l2) / (0.3*c1 + 0.6*c2 + 0.1*c3)
    movsd .c03(%rip), %xmm8
    mulsd %xmm11, %xmm8         # 0.3*c1
    movsd .c06(%rip), %xmm11
    mulsd %xmm9, %xmm11         # 0.6*c2
    addsd %xmm11, %xmm8
    movsd .c01(%rip), %xmm11
    mulsd %xmm7, %xmm11         # 0.1*c3
    addsd %xmm11, %xmm8         # weight sum
    
    movsd .c03(%rip), %xmm11
    mulsd %xmm6, %xmm11         # l0
    movsd %xmm11, %xmm12
    # Need c1 again... store it
    # Actually, recalculate or use stack
    
    # Store left and right reconstructed values
    mov %r14, %rax
    add $1, %rax
    imul $56, %rax
    lea -800(%rbp), %rcx
    mov %r15, %rbx
    imul $8, %rbx
    
    # For now, store right in xmm5, will handle left later
    # Store right
    movsd %xmm5, (%rcx, %rax, 1)
    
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
.signmask_single: .quad 0x8000000000000000
