.att_syntax prefix
.globl spark_weno

spark_weno:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $256, %rsp
    
    # Parameters (System V AMD64 ABI):
    # rdi = n
    # rsi = q
    # rdx = flat
    # xmm0 = smalldens (passed as double in xmm0)
    # xmm1 = smallpres (passed as double in xmm1)
    # r8 = qm
    # r9 = qp
    
    mov %rdi, %r12              # r12 = n
    mov %rsi, %r13              # r13 = q
    mov %rdx, %r14              # r14 = flat
    movsd %xmm0, -8(%rbp)       # smalldens at -8(%rbp)
    movsd %xmm1, -16(%rbp)      # smallpres at -16(%rbp)
    mov %r8, %r15               # r15 = qm
    mov %r9, %rbx               # rbx = qp
    
    xor %r10, %r10              # r10 = cell index i
    
.Lcell_loop:
    cmp %r12, %r10
    jge .Ldone
    
    xor %r11, %r11              # r11 = variable index v
    
.Lvar_loop:
    cmp $7, %r11
    jge .Lnext_cell
    
    # Load s0, s1, s2, s3, s4
    # s0 = q[7*(i-2+2)+v] = q[7*i+v]
    mov %r10, %rax
    imul $7, %rax
    add %r11, %rax
    movsd (%r13,%rax,8), %xmm0  # s0
    
    # s1 = q[7*(i-1+2)+v] = q[7*(i+1)+v]
    mov %r10, %rax
    add $1, %rax
    imul $7, %rax
    add %r11, %rax
    movsd (%r13,%rax,8), %xmm1  # s1
    
    # s2 = q[7*(i+2)+v] = q[7*(i+2)+v]
    mov %r10, %rax
    add $2, %rax
    imul $7, %rax
    add %r11, %rax
    movsd (%r13,%rax,8), %xmm2  # s2
    
    # s3 = q[7*(i+1+2)+v] = q[7*(i+3)+v]
    mov %r10, %rax
    add $3, %rax
    imul $7, %rax
    add %r11, %rax
    movsd (%r13,%rax,8), %xmm3  # s3
    
    # s4 = q[7*(i+2+2)+v] = q[7*(i+4)+v]
    mov %r10, %rax
    add $4, %rax
    imul $7, %rax
    add %r11, %rax
    movsd (%r13,%rax,8), %xmm4  # s4
    
    # b1 = 13/12 (s0 - 2 s1 + s2)^2 + 1/4 (s0 - 4 s1 + 3 s2)^2
    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    mulsd .Lc2(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5
    movsd %xmm5, %xmm6
    mulsd %xmm6, %xmm6         # (s0 - 2*s1 + s2)^2
    mulsd .Lc13_12(%rip), %xmm6
    
    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm7
    mulsd .Lc4(%rip), %xmm7
    subsd %xmm7, %xmm5
    movsd %xmm2, %xmm7
    mulsd .Lc3(%rip), %xmm7
    addsd %xmm7, %xmm5
    movsd %xmm5, %xmm7
    mulsd %xmm7, %xmm7         # (s0 - 4*s1 + 3*s2)^2
    mulsd .Lc0_25(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -32(%rbp)     # b1
    
    # b2 = 13/12 (s1 - 2 s2 + s3)^2 + 1/4 (s1 - s3)^2
    movsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    mulsd .Lc2(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm3, %xmm5
    movsd %xmm5, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .Lc13_12(%rip), %xmm6
    
    movsd %xmm1, %xmm5
    subsd %xmm3, %xmm5
    movsd %xmm5, %xmm7
    mulsd %xmm7, %xmm7
    mulsd .Lc0_25(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -40(%rbp)     # b2
    
    # b3 = 13/12 (s2 - 2 s3 + s4)^2 + 1/4 (3 s2 - 4 s3 + s4)^2
    movsd %xmm2, %xmm5
    movsd %xmm3, %xmm6
    mulsd .Lc2(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .Lc13_12(%rip), %xmm6
    
    movsd %xmm2, %xmm5
    mulsd .Lc3(%rip), %xmm5
    movsd %xmm3, %xmm7
    mulsd .Lc4(%rip), %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, %xmm7
    mulsd %xmm7, %xmm7
    mulsd .Lc0_25(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -48(%rbp)     # b3
    
    # tau = |b1 - b3|
    movsd -32(%rbp), %xmm5
    movsd -48(%rbp), %xmm6
    subsd %xmm6, %xmm5
    movapd %xmm5, %xmm6
    pxor %xmm7, %xmm7
    cmpltsd %xmm5, %xmm7
    movabsq $0x8000000000000000, %rax
    movq %rax, %xmm8
    andpd %xmm8, %xmm6
    andnpd %xmm5, %xmm7
    orpd %xmm6, %xmm7
    movsd %xmm7, -56(%rbp)     # tau
    
    movsd .Leps(%rip), %xmm9
    
    # c1 = 1 + tau / (b1 + 1e-36)
    movsd -32(%rbp), %xmm5
    addsd %xmm9, %xmm5
    movsd -56(%rbp), %xmm6
    divsd %xmm5, %xmm6
    addsd .Lc1(%rip), %xmm6
    movsd %xmm6, -64(%rbp)
    
    # c2 = 1 + tau / (b2 + 1e-36)
    movsd -40(%rbp), %xmm5
    addsd %xmm9, %xmm5
    movsd -56(%rbp), %xmm6
    divsd %xmm5, %xmm6
    addsd .Lc1(%rip), %xmm6
    movsd %xmm6, -72(%rbp)
    
    # c3 = 1 + tau / (b3 + 1e-36)
    movsd -48(%rbp), %xmm5
    addsd %xmm9, %xmm5
    movsd -56(%rbp), %xmm6
    divsd %xmm5, %xmm6
    addsd .Lc1(%rip), %xmm6
    movsd %xmm6, -80(%rbp)
    
    # Right-face candidates
    # cr1 = (2 s0 - 7 s1 + 11 s2)/6
    movsd %xmm0, %xmm5
    mulsd .Lc2(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd .Lc7(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd .Lc11(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .Lc1_6(%rip), %xmm5
    movsd %xmm5, -88(%rbp)
    
    # cr2 = (-s1 + 5 s2 + 2 s3)/6
    movsd %xmm1, %xmm5
    mulsd .Lc_neg1(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd .Lc5(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd .Lc2(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .Lc1_6(%rip), %xmm5
    movsd %xmm5, -96(%rbp)
    
    # cr3 = (2 s2 + 5 s3 - s4)/6
    movsd %xmm2, %xmm5
    mulsd .Lc2(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd .Lc5(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd .Lc_neg1(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .Lc1_6(%rip), %xmm5
    movsd %xmm5, -104(%rbp)
    
    # Left-face candidates
    # cl1 = (-s0 + 5 s1 + 2 s2)/6
    movsd %xmm0, %xmm5
    mulsd .Lc_neg1(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd .Lc5(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd .Lc2(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .Lc1_6(%rip), %xmm5
    movsd %xmm5, -112(%rbp)
    
    # cl2 = (2 s1 + 5 s2 - s3)/6
    movsd %xmm1, %xmm5
    mulsd .Lc2(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd .Lc5(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd .Lc_neg1(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .Lc1_6(%rip), %xmm5
    movsd %xmm5, -120(%rbp)
    
    # cl3 = (11 s2 - 7 s3 + 2 s4)/6
    movsd %xmm2, %xmm5
    mulsd .Lc11(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd .Lc7(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd .Lc2(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .Lc1_6(%rip), %xmm5
    movsd %xmm5, -128(%rbp)
    
    # Right weighted sum denominator
    movsd -64(%rbp), %xmm5
    mulsd .Lw_r1(%rip), %xmm5
    movsd -72(%rbp), %xmm6
    mulsd .Lw_r2(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd -80(%rbp), %xmm6
    mulsd .Lw_r3(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -136(%rbp)
    
    # Right face value
    movsd -88(%rbp), %xmm5
    movsd -64(%rbp), %xmm6
    mulsd .Lw_r1(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd -96(%rbp), %xmm6
    movsd -72(%rbp), %xmm7
    mulsd .Lw_r2(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd -104(%rbp), %xmm6
    movsd -80(%rbp), %xmm7
    mulsd .Lw_r3(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    divsd -136(%rbp), %xmm5
    movsd %xmm5, -144(%rbp)
    
    # Left face value
    movsd -112(%rbp), %xmm5
    movsd -64(%rbp), %xmm6
    mulsd .Lw_l1(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd -120(%rbp), %xmm6
    movsd -72(%rbp), %xmm7
    mulsd .Lw_l2(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd -128(%rbp), %xmm6
    movsd -80(%rbp), %xmm7
    mulsd .Lw_l3(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    divsd -136(%rbp), %xmm5
    movsd %xmm5, -152(%rbp)
    
    # Mix with flat: face = flat[i] * face + (1 - flat[i]) * s2
    movsd (%r14,%r10,8), %xmm5  # flat[i]
    movsd .Lc1(%rip), %xmm6
    subsd %xmm5, %xmm6         # 1 - flat[i]
    
    movsd -144(%rbp), %xmm7    # right
    mulsd %xmm5, %xmm7
    movsd %xmm2, %xmm8         # s2
    mulsd %xmm6, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, -144(%rbp)
    
    movsd -152(%rbp), %xmm7    # left
    mulsd %xmm5, %xmm7
    movsd %xmm2, %xmm8         # s2
    mulsd %xmm6, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, -152(%rbp)
    
    # Monotonicity: if (right - s2) * (s2 - left) <= 0, both = s2
    movsd -144(%rbp), %xmm5    # right
    subsd %xmm2, %xmm5         # right - s2
    movsd %xmm2, %xmm6         # s2
    subsd -152(%rbp), %xmm6    # s2 - left
    mulsd %xmm6, %xmm5         # (right - s2) * (s2 - left)
    
    xorpd %xmm6, %xmm6
    cmpltsd %xmm5, %xmm6       # check if product < 0
    cmpeqsd %xmm5, %xmm5       # sets xmm5 to all 1s if == 0
    orpd %xmm6, %xmm5          # combine conditions
    
    movsd %xmm2, %xmm6         # s2
    andpd %xmm5, %xmm6
    movsd -144(%rbp), %xmm7
    andnpd %xmm5, %xmm7
    orpd %xmm6, %xmm7
    movsd %xmm7, -144(%rbp)
    
    movsd %xmm2, %xmm6         # s2
    andpd %xmm5, %xmm6
    movsd -152(%rbp), %xmm7
    andnpd %xmm5, %xmm7
    orpd %xmm6, %xmm7
    movsd %xmm7, -152(%rbp)
    
    # Store qm and qp
    mov %r10, %rax
    imul $7, %rax
    add %r11, %rax
    
    movsd -152(%rbp), %xmm5
    movsd %xmm5, (%r15,%rax,8)  # qm[7*i+v] = left
    
    movsd -144(%rbp), %xmm5
    movsd %xmm5, (%rbx,%rax,8)   # qp[7*i+v] = right
    
    inc %r11
    jmp .Lvar_loop
    
.Lnext_cell:
    mov %r10, %rax
    imul $7, %rax
    
    # Enforce density floor in qm
    movsd (%r15,%rax,8), %xmm5
    movsd -8(%rbp), %xmm6
    cmpltsd %xmm6, %xmm5
    andpd %xmm5, %xmm6
    movsd (%r15,%rax,8), %xmm7
    andnpd %xmm5, %xmm7
    orpd %xmm6, %xmm7
    movsd %xmm7, (%r15,%rax,8)
    
    # Enforce density floor in qp
    movsd (%rbx,%rax,8), %xmm5
    movsd -8(%rbp), %xmm6
    cmpltsd %xmm6, %xmm5
    andpd %xmm5, %xmm6
    movsd (%rbx,%rax,8), %xmm7
    andnpd %xmm5, %xmm7
    orpd %xmm6, %xmm7
    movsd %xmm7, (%rbx,%rax,8)
    
    # Enforce pressure floor in qm (variable 4)
    add $32, %rax                # offset for pressure (4*8)
    movsd (%r15,%rax), %xmm5
    movsd -16(%rbp), %xmm6
    cmpltsd %xmm6, %xmm5
    andpd %xmm5, %xmm6
    movsd (%r15,%rax), %xmm7
    andnpd %xmm5, %xmm7
    orpd %xmm6, %xmm7
    movsd %xmm7, (%r15,%rax)
    
    # Enforce pressure floor in qp
    movsd (%rbx,%rax), %xmm5
    movsd -16(%rbp), %xmm6
    cmpltsd %xmm6, %xmm5
    andpd %xmm5, %xmm6
    movsd (%rbx,%rax), %xmm7
    andnpd %xmm5, %xmm7
    orpd %xmm6, %xmm7
    movsd %xmm7, (%rbx,%rax)
    
    inc %r10
    jmp .Lcell_loop
    
.Ldone:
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
.Lc_neg1:  .double -1.0
.Lc1:      .double 1.0
.Lc2:      .double 2.0
.Lc3:      .double 3.0
.Lc4:      .double 4.0
.Lc5:      .double 5.0
.Lc7:      .double 7.0
.Lc11:     .double 11.0
.Lc0_25:   .double 0.25
.Lc13_12:  .double 1.08333333333333333
.Lc1_6:    .double 0.16666666666666667
.Leps:     .double 1e-36
.Lw_r1:    .double 0.1
.Lw_r2:    .double 0.6
.Lw_r3:    .double 0.3
.Lw_l1:    .double 0.3
.Lw_l2:    .double 0.6
.Lw_l3:    .double 0.1
