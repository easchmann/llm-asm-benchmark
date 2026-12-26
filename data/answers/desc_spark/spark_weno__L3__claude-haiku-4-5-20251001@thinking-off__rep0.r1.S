.att_syntax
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
    
    movsd %xmm0, -8(%rbp)
    movsd %xmm1, -16(%rbp)
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    mov %r8, %rbx
    
    xor %r10, %r10
    
.Lcell_loop:
    cmp %r10, %r12
    jle .Ldone
    
    xor %r11, %r11
    
.Lvar_loop:
    cmp $7, %r11
    jge .Lnext_cell
    
    # Load s0, s1, s2, s3, s4
    mov %r10, %rax
    sub $2, %rax
    add $2, %rax
    imul $56, %rax
    add %r11, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm2
    
    mov %r10, %rax
    sub $1, %rax
    add $2, %rax
    imul $7, %rax
    add %r11, %rax
    movsd (%r13,%rax,8), %xmm3
    
    mov %r10, %rax
    add $2, %rax
    imul $7, %rax
    add %r11, %rax
    movsd (%r13,%rax,8), %xmm4
    
    mov %r10, %rax
    add $1, %rax
    add $2, %rax
    imul $7, %rax
    add %r11, %rax
    movsd (%r13,%rax,8), %xmm5
    
    mov %r10, %rax
    add $2, %rax
    add $2, %rax
    imul $7, %rax
    add %r11, %rax
    movsd (%r13,%rax,8), %xmm6
    
    # b1
    movsd %xmm2, %xmm7
    movsd %xmm3, %xmm8
    addsd %xmm8, %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm4, %xmm7
    movsd %xmm7, %xmm9
    mulsd %xmm9, %xmm9
    mulsd .Lc13_12(%rip), %xmm9
    
    movsd %xmm2, %xmm7
    movsd %xmm3, %xmm8
    mulsd .Lc4(%rip), %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm4, %xmm8
    mulsd .Lc3(%rip), %xmm8
    addsd %xmm8, %xmm7
    mulsd %xmm7, %xmm7
    mulsd .Lc0_25(%rip), %xmm7
    addsd %xmm7, %xmm9
    movsd %xmm9, -32(%rbp)
    
    # b2
    movsd %xmm3, %xmm7
    movsd %xmm4, %xmm8
    addsd %xmm8, %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm5, %xmm7
    movsd %xmm7, %xmm9
    mulsd %xmm9, %xmm9
    mulsd .Lc13_12(%rip), %xmm9
    
    movsd %xmm3, %xmm7
    subsd %xmm5, %xmm7
    mulsd %xmm7, %xmm7
    mulsd .Lc0_25(%rip), %xmm7
    addsd %xmm7, %xmm9
    movsd %xmm9, -40(%rbp)
    
    # b3
    movsd %xmm4, %xmm7
    movsd %xmm5, %xmm8
    addsd %xmm8, %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, %xmm9
    mulsd %xmm9, %xmm9
    mulsd .Lc13_12(%rip), %xmm9
    
    movsd %xmm4, %xmm7
    mulsd .Lc3(%rip), %xmm7
    movsd %xmm5, %xmm8
    mulsd .Lc4(%rip), %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm6, %xmm7
    mulsd %xmm7, %xmm7
    mulsd .Lc0_25(%rip), %xmm7
    addsd %xmm7, %xmm9
    movsd %xmm9, -48(%rbp)
    
    # tau = |b1 - b3|
    movsd -32(%rbp), %xmm7
    movsd -48(%rbp), %xmm8
    subsd %xmm8, %xmm7
    
    movsd %xmm7, %xmm8
    xorpd %xmm9, %xmm9
    cmpltsd %xmm7, %xmm9
    andpd %xmm9, %xmm7
    movabsq $0x8000000000000000, %rax
    movq %rax, %xmm10
    andpd %xmm10, %xmm8
    orpd %xmm8, %xmm7
    movsd %xmm7, -56(%rbp)
    
    movsd .Leps(%rip), %xmm9
    
    # c1
    movsd -32(%rbp), %xmm7
    addsd %xmm9, %xmm7
    movsd -56(%rbp), %xmm8
    divsd %xmm7, %xmm8
    addsd .Lc1(%rip), %xmm8
    movsd %xmm8, -64(%rbp)
    
    # c2
    movsd -40(%rbp), %xmm7
    addsd %xmm9, %xmm7
    movsd -56(%rbp), %xmm8
    divsd %xmm7, %xmm8
    addsd .Lc1(%rip), %xmm8
    movsd %xmm8, -72(%rbp)
    
    # c3
    movsd -48(%rbp), %xmm7
    addsd %xmm9, %xmm7
    movsd -56(%rbp), %xmm8
    divsd %xmm7, %xmm8
    addsd .Lc1(%rip), %xmm8
    movsd %xmm8, -80(%rbp)
    
    # cr1
    movsd %xmm2, %xmm7
    mulsd .Lc2(%rip), %xmm7
    movsd %xmm3, %xmm8
    mulsd .Lc7(%rip), %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm4, %xmm8
    mulsd .Lc11(%rip), %xmm8
    addsd %xmm8, %xmm7
    mulsd .Lc1_6(%rip), %xmm7
    movsd %xmm7, -88(%rbp)
    
    # cr2
    movsd %xmm3, %xmm7
    mulsd .Lc_neg1(%rip), %xmm7
    movsd %xmm4, %xmm8
    mulsd .Lc5(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm5, %xmm8
    mulsd .Lc2(%rip), %xmm8
    addsd %xmm8, %xmm7
    mulsd .Lc1_6(%rip), %xmm7
    movsd %xmm7, -96(%rbp)
    
    # cr3
    movsd %xmm4, %xmm7
    mulsd .Lc2(%rip), %xmm7
    movsd %xmm5, %xmm8
    mulsd .Lc5(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm6, %xmm8
    mulsd .Lc_neg1(%rip), %xmm8
    addsd %xmm8, %xmm7
    mulsd .Lc1_6(%rip), %xmm7
    movsd %xmm7, -104(%rbp)
    
    # cl1
    movsd %xmm2, %xmm7
    mulsd .Lc_neg1(%rip), %xmm7
    movsd %xmm3, %xmm8
    mulsd .Lc5(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm4, %xmm8
    mulsd .Lc2(%rip), %xmm8
    addsd %xmm8, %xmm7
    mulsd .Lc1_6(%rip), %xmm7
    movsd %xmm7, -112(%rbp)
    
    # cl2
    movsd %xmm3, %xmm7
    mulsd .Lc2(%rip), %xmm7
    movsd %xmm4, %xmm8
    mulsd .Lc5(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm5, %xmm8
    mulsd .Lc_neg1(%rip), %xmm8
    addsd %xmm8, %xmm7
    mulsd .Lc1_6(%rip), %xmm7
    movsd %xmm7, -120(%rbp)
    
    # cl3
    movsd %xmm4, %xmm7
    mulsd .Lc11(%rip), %xmm7
    movsd %xmm5, %xmm8
    mulsd .Lc7(%rip), %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm6, %xmm8
    mulsd .Lc2(%rip), %xmm8
    addsd %xmm8, %xmm7
    mulsd .Lc1_6(%rip), %xmm7
    movsd %xmm7, -128(%rbp)
    
    # weight_sum_r
    movsd -64(%rbp), %xmm7
    mulsd .Lw_r1(%rip), %xmm7
    movsd -72(%rbp), %xmm8
    mulsd .Lw_r2(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd -80(%rbp), %xmm8
    mulsd .Lw_r3(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, -136(%rbp)
    
    # right
    movsd -88(%rbp), %xmm7
    mulsd -64(%rbp), %xmm7
    mulsd .Lw_r1(%rip), %xmm7
    movsd -96(%rbp), %xmm8
    mulsd -72(%rbp), %xmm8
    mulsd .Lw_r2(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd -104(%rbp), %xmm8
    mulsd -80(%rbp), %xmm8
    mulsd .Lw_r3(%rip), %xmm8
    addsd %xmm8, %xmm7
    divsd -136(%rbp), %xmm7
    movsd %xmm7, -144(%rbp)
    
    # left
    movsd -112(%rbp), %xmm7
    mulsd -64(%rbp), %xmm7
    mulsd .Lw_l1(%rip), %xmm7
    movsd -120(%rbp), %xmm8
    mulsd -72(%rbp), %xmm8
    mulsd .Lw_l2(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd -128(%rbp), %xmm8
    mulsd -80(%rbp), %xmm8
    mulsd .Lw_l3(%rip), %xmm8
    addsd %xmm8, %xmm7
    divsd -136(%rbp), %xmm7
    movsd %xmm7, -152(%rbp)
    
    # Mix with flat
    movsd (%r14,%r10,8), %xmm7
    movsd .Lc1(%rip), %xmm8
    subsd %xmm7, %xmm8
    
    movsd -144(%rbp), %xmm9
    mulsd %xmm7, %xmm9
    movsd %xmm4, %xmm10
    mulsd %xmm8, %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm9, -144(%rbp)
    
    movsd -152(%rbp), %xmm9
    mulsd %xmm7, %xmm9
    movsd %xmm4, %xmm10
    mulsd %xmm8, %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm9, -152(%rbp)
    
    # Monotonicity
    movsd -144(%rbp), %xmm7
    subsd %xmm4, %xmm7
    movsd %xmm4, %xmm8
    subsd -152(%rbp), %xmm8
    mulsd %xmm8, %xmm7
    
    xorpd %xmm8, %xmm8
    cmpnltsd %xmm7, %xmm8
    
    movsd %xmm4, %xmm9
    andnpd %xmm8, %xmm9
    movsd -144(%rbp), %xmm10
    andpd %xmm8, %xmm10
    orpd %xmm9, %xmm10
    movsd %xmm10, -144(%rbp)
    
    movsd %xmm4, %xmm9
    andnpd %xmm8, %xmm9
    movsd -152(%rbp), %xmm10
    andpd %xmm8, %xmm10
    orpd %xmm9, %xmm10
    movsd %xmm10, -152(%rbp)
    
    # Store
    mov %r10, %rax
    imul $7, %rax
    add %r11, %rax
    
    movsd -152(%rbp), %xmm7
    movsd %xmm7, (%r15,%rax,8)
    
    movsd -144(%rbp), %xmm7
    movsd %xmm7, (%rbx,%rax,8)
    
    inc %r11
    jmp .Lvar_loop
    
.Lnext_cell:
    mov %r10, %rax
    imul $7, %rax
    
    # qm density
    movsd (%r15,%rax,8), %xmm7
    movsd -8(%rbp), %xmm8
    cmpltsd %xmm8, %xmm7
    andpd %xmm7, %xmm8
    movsd (%r15,%rax,8), %xmm9
    andnpd %xmm7, %xmm9
    orpd %xmm8, %xmm9
    movsd %xmm9, (%r15,%rax,8)
    
    # qp density
    movsd (%rbx,%rax,8), %xmm7
    movsd -8(%rbp), %xmm8
    cmpltsd %xmm8, %xmm7
    andpd %xmm7, %xmm8
    movsd (%rbx,%rax,8), %xmm9
    andnpd %xmm7, %xmm9
    orpd %xmm8, %xmm9
    movsd %xmm9, (%rbx,%rax,8)
    
    # qm pressure
    movsd 32(%r15,%rax,8), %xmm7
    movsd -16(%rbp), %xmm8
    cmpltsd %xmm8, %xmm7
    andpd %xmm7, %xmm8
    movsd 32(%r15,%rax,8), %xmm9
    andnpd %xmm7, %xmm9
    orpd %xmm8, %xmm9
    movsd %xmm9, 32(%r15,%rax,8)
    
    # qp pressure
    movsd 32(%rbx,%rax,8), %xmm7
    movsd -16(%rbp), %xmm8
    cmpltsd %xmm8, %xmm7
    andpd %xmm7, %xmm8
    movsd 32(%rbx,%rax,8), %xmm9
    andnpd %xmm7, %xmm9
    orpd %xmm8, %xmm9
    movsd %xmm9, 32(%rbx,%rax,8)
    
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
