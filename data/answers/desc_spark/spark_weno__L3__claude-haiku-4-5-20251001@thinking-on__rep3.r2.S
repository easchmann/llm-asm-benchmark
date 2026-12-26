.text
.globl spark_weno

spark_weno:
    # Arguments (System V x86-64 calling convention):
    # rdi = n
    # rsi = q
    # rdx = flat
    # xmm0 = smalldens
    # xmm1 = smallpres
    # rcx = qm
    # r8 = qp
    
    pushq %rbp
    movq %rsp, %rbp
    subq $256, %rsp
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movsd %xmm0, -8(%rbp)        # save smalldens
    movsd %xmm1, -16(%rbp)       # save smallpres
    
    xorq %r12, %r12              # i = 0 (cell counter)
    
.cell_loop:
    cmpq %rdi, %r12
    jge .done_cells
    
    xorq %r13, %r13              # v = 0 (variable counter)
    
.var_loop:
    cmpq $7, %r13
    jge .end_var_loop
    
    # Load s0, s1, s2, s3, s4 for variable v
    movq %r12, %rax
    imulq $7, %rax
    addq %r13, %rax
    movsd (%rsi,%rax,8), %xmm2   # s0
    
    movq %r12, %rax
    addq $1, %rax
    imulq $7, %rax
    addq %r13, %rax
    movsd (%rsi,%rax,8), %xmm3   # s1
    
    movq %r12, %rax
    addq $2, %rax
    imulq $7, %rax
    addq %r13, %rax
    movsd (%rsi,%rax,8), %xmm4   # s2
    
    movq %r12, %rax
    addq $3, %rax
    imulq $7, %rax
    addq %r13, %rax
    movsd (%rsi,%rax,8), %xmm5   # s3
    
    movq %r12, %rax
    addq $4, %rax
    imulq $7, %rax
    addq %r13, %rax
    movsd (%rsi,%rax,8), %xmm6   # s4
    
    # Save s values
    movsd %xmm2, -32(%rbp)
    movsd %xmm3, -40(%rbp)
    movsd %xmm4, -48(%rbp)
    movsd %xmm5, -56(%rbp)
    movsd %xmm6, -64(%rbp)
    
    # Compute b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
    movsd %xmm2, %xmm7
    addsd %xmm4, %xmm7
    subsd %xmm3, %xmm7
    subsd %xmm3, %xmm7
    movsd %xmm7, %xmm10
    mulsd %xmm7, %xmm10
    mulsd const_13_12(%rip), %xmm10
    
    movsd %xmm2, %xmm8
    subsd %xmm3, %xmm8
    subsd %xmm3, %xmm8
    subsd %xmm3, %xmm8
    subsd %xmm3, %xmm8
    addsd %xmm4, %xmm8
    addsd %xmm4, %xmm8
    addsd %xmm4, %xmm8
    movsd %xmm8, %xmm9
    mulsd %xmm8, %xmm9
    mulsd const_1_4(%rip), %xmm9
    addsd %xmm9, %xmm10
    movsd %xmm10, -72(%rbp)
    
    # Compute b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
    movsd %xmm3, %xmm7
    addsd %xmm5, %xmm7
    subsd %xmm4, %xmm7
    subsd %xmm4, %xmm7
    movsd %xmm7, %xmm10
    mulsd %xmm7, %xmm10
    mulsd const_13_12(%rip), %xmm10
    
    movsd %xmm3, %xmm8
    subsd %xmm5, %xmm8
    movsd %xmm8, %xmm9
    mulsd %xmm8, %xmm9
    mulsd const_1_4(%rip), %xmm9
    addsd %xmm9, %xmm10
    movsd %xmm10, -80(%rbp)
    
    # Compute b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
    movsd %xmm4, %xmm7
    addsd %xmm6, %xmm7
    subsd %xmm5, %xmm7
    subsd %xmm5, %xmm7
    movsd %xmm7, %xmm10
    mulsd %xmm7, %xmm10
    mulsd const_13_12(%rip), %xmm10
    
    movsd %xmm4, %xmm8
    addsd %xmm4, %xmm8
    addsd %xmm4, %xmm8
    subsd %xmm5, %xmm8
    subsd %xmm5, %xmm8
    subsd %xmm5, %xmm8
    subsd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    movsd %xmm8, %xmm9
    mulsd %xmm8, %xmm9
    mulsd const_1_4(%rip), %xmm9
    addsd %xmm9, %xmm10
    movsd %xmm10, -88(%rbp)
    
    # Compute tau = |b1 - b3|
    movsd -72(%rbp), %xmm10
    subsd -88(%rbp), %xmm10
    andpd const_absmask(%rip), %xmm10
    movsd %xmm10, -96(%rbp)
    
    # Compute weights c_k = 1 + tau/(b_k + 1e-36)
    movsd %xmm10, %xmm7
    movsd const_eps(%rip), %xmm8
    
    movsd -72(%rbp), %xmm10
    addsd %xmm8, %xmm10
    movsd %xmm7, %xmm11
    divsd %xmm10, %xmm11
    addsd const_1(%rip), %xmm11
    movsd %xmm11, -104(%rbp)
    
    movsd -80(%rbp), %xmm10
    addsd %xmm8, %xmm10
    movsd %xmm7, %xmm11
    divsd %xmm10, %xmm11
    addsd const_1(%rip), %xmm11
    movsd %xmm11, -112(%rbp)
    
    movsd -88(%rbp), %xmm10
    addsd %xmm8, %xmm10
    movsd %xmm7, %xmm11
    divsd %xmm10, %xmm11
    addsd const_1(%rip), %xmm11
    movsd %xmm11, -120(%rbp)
    
    # Right face candidates: p1, p2, p3
    movsd -32(%rbp), %xmm2
    movsd -40(%rbp), %xmm3
    movsd -48(%rbp), %xmm4
    
    movsd %xmm2, %xmm7
    addsd %xmm2, %xmm7
    movsd %xmm3, %xmm9
    mulsd const_7(%rip), %xmm9
    subsd %xmm9, %xmm7
    movsd %xmm4, %xmm9
    mulsd const_11(%rip), %xmm9
    addsd %xmm9, %xmm7
    divsd const_6(%rip), %xmm7
    movsd %xmm7, -128(%rbp)
    
    movsd -56(%rbp), %xmm5
    movsd %xmm3, %xmm8
    mulsd const_minus_one(%rip), %xmm8
    movsd %xmm4, %xmm9
    mulsd const_5(%rip), %xmm9
    addsd %xmm9, %xmm8
    addsd %xmm5, %xmm8
    addsd %xmm5, %xmm8
    divsd const_6(%rip), %xmm8
    movsd %xmm8, -136(%rbp)
    
    movsd -64(%rbp), %xmm6
    movsd %xmm4, %xmm9
    addsd %xmm4, %xmm9
    movsd %xmm5, %xmm10
    mulsd const_5(%rip), %xmm10
    addsd %xmm10, %xmm9
    subsd %xmm6, %xmm9
    divsd const_6(%rip), %xmm9
    movsd %xmm9, -144(%rbp)
    
    # Right face weighted sum
    movsd -104(%rbp), %xmm11
    mulsd const_0_1(%rip), %xmm11
    movsd -112(%rbp), %xmm12
    mulsd const_0_6(%rip), %xmm12
    movsd -120(%rbp), %xmm13
    mulsd const_0_3(%rip), %xmm13
    
    movsd %xmm11, %xmm14
    addsd %xmm12, %xmm14
    addsd %xmm13, %xmm14
    
    movsd -128(%rbp), %xmm7
    mulsd %xmm11, %xmm7
    movsd -136(%rbp), %xmm8
    mulsd %xmm12, %xmm8
    addsd %xmm8, %xmm7
    movsd -144(%rbp), %xmm9
    mulsd %xmm13, %xmm9
    addsd %xmm9, %xmm7
    divsd %xmm14, %xmm7
    movsd %xmm7, -152(%rbp)
    
    # Left face candidates: q1, q2, q3
    movsd -32(%rbp), %xmm2
    movsd -40(%rbp), %xmm3
    movsd -48(%rbp), %xmm4
    
    movsd %xmm2, %xmm7
    mulsd const_minus_one(%rip), %xmm7
    movsd %xmm3, %xmm9
    mulsd const_5(%rip), %xmm9
    addsd %xmm9, %xmm7
    addsd %xmm4, %xmm7
    addsd %xmm4, %xmm7
    divsd const_6(%rip), %xmm7
    movsd %xmm7, -160(%rbp)
    
    movsd -56(%rbp), %xmm5
    movsd %xmm3, %xmm8
    addsd %xmm3, %xmm8
    movsd %xmm4, %xmm9
    mulsd const_5(%rip), %xmm9
    addsd %xmm9, %xmm8
    subsd %xmm5, %xmm8
    divsd const_6(%rip), %xmm8
    movsd %xmm8, -168(%rbp)
    
    movsd -64(%rbp), %xmm6
    movsd %xmm4, %xmm9
    mulsd const_11(%rip), %xmm9
    movsd %xmm5, %xmm10
    mulsd const_7(%rip), %xmm10
    subsd %xmm10, %xmm9
    addsd %xmm6, %xmm9
    addsd %xmm6, %xmm9
    divsd const_6(%rip), %xmm9
    movsd %xmm9, -176(%rbp)
    
    # Left face weighted sum
    movsd -104(%rbp), %xmm11
    mulsd const_0_3(%rip), %xmm11
    movsd -112(%rbp), %xmm12
    mulsd const_0_6(%rip), %xmm12
    movsd -120(%rbp), %xmm13
    mulsd const_0_1(%rip), %xmm13
    
    movsd %xmm11, %xmm14
    addsd %xmm12, %xmm14
    addsd %xmm13, %xmm14
    
    movsd -160(%rbp), %xmm7
    mulsd %xmm11, %xmm7
    movsd -168(%rbp), %xmm8
    mulsd %xmm12, %xmm8
    addsd %xmm8, %xmm7
    movsd -176(%rbp), %xmm9
    mulsd %xmm13, %xmm9
    addsd %xmm9, %xmm7
    divsd %xmm14, %xmm7
    movsd %xmm7, -184(%rbp)
    
    # Mix with flat[i]
    movq %r12, %rax
    movsd (%rdx,%rax,8), %xmm10
    
    movsd -152(%rbp), %xmm7
    mulsd %xmm10, %xmm7
    movsd -48(%rbp), %xmm4
    movsd const_1(%rip), %xmm8
    subsd %xmm10, %xmm8
    movsd %xmm4, %xmm9
    mulsd %xmm8, %xmm9
    addsd %xmm9, %xmm7
    movsd %xmm7, -192(%rbp)
    
    movsd -184(%rbp), %xmm7
    mulsd %xmm10, %xmm7
    movsd -48(%rbp), %xmm4
    movsd const_1(%rip), %xmm8
    subsd %xmm10, %xmm8
    movsd %xmm4, %xmm9
    mulsd %xmm8, %xmm9
    addsd %xmm9, %xmm7
    movsd %xmm7, -200(%rbp)
    
    # Monotonicity check
    movsd -192(%rbp), %xmm4
    movsd -48(%rbp), %xmm2
    movsd -200(%rbp), %xmm3
    
    movsd %xmm4, %xmm5
    subsd %xmm2, %xmm5
    movsd %xmm2, %xmm6
    subsd %xmm3, %xmm6
    mulsd %xmm6, %xmm5
    
    xorpd %xmm7, %xmm7
    comisd %xmm7, %xmm5
    ja .use_computed_values
    
    movsd %xmm2, -192(%rbp)
    movsd %xmm2, -200(%rbp)
    
.use_computed_values:
    # Store to qm and qp
    movq %r12, %rax
    imulq $7, %rax
    addq %r13, %rax
    
    movsd -200(%rbp), %xmm7
    movsd %xmm7, (%rcx,%rax,8)
    movsd -192(%rbp), %xmm7
    movsd %xmm7, (%r8,%rax,8)
    
    incq %r13
    jmp .var_loop
    
.end_var_loop:
    # Enforce minimum density and pressure
    xorq %r13, %r13
    
.limit_loop:
    cmpq $7, %r13
    jge .next_cell
    
    movq %r12, %rax
    imulq $7, %rax
    addq %r13, %rax
    
    cmpq $0, %r13
    jne .check_pressure
    
    # Enforce density
    movsd (%rcx,%rax,8), %xmm0
    movsd -8(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%rcx,%rax,8)
    
    movsd (%r8,%rax,8), %xmm0
    movsd -8(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%r8,%rax,8)
    
    incq %r13
    jmp .limit_loop
    
.check_pressure:
    cmpq $4, %r13
    jne .next_limit
    
    # Enforce pressure
    movsd (%rcx,%rax,8), %xmm0
    movsd -16(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%rcx,%rax,8)
    
    movsd (%r8,%rax,8), %xmm0
    movsd -16(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%r8,%rax,8)
    
.next_limit:
    incq %r13
    jmp .limit_loop
    
.next_cell:
    incq %r12
    jmp .cell_loop
    
.done_cells:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    
    movq %rbp, %rsp
    popq %rbp
    ret

.section .rodata
.align 16
const_1:         .double 1.0
const_5:         .double 5.0
const_6:         .double 6.0
const_7:         .double 7.0
const_11:        .double 11.0
const_0_1:       .double 0.1
const_0_3:       .double 0.3
const_0_6:       .double 0.6
const_13_12:     .double 1.083333333333333
const_1_4:       .double 0.25
const_eps:       .double 1e-36
const_minus_one: .double -1.0
const_absmask:   .quad 0x7fffffffffffffff
                 .quad 0x7fffffffffffffff
