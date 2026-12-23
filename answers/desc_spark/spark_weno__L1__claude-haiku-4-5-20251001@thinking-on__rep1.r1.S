.globl spark_weno
.text

spark_weno:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    subq $32, %rsp
    movsd %xmm0, 0(%rsp)    # smalldens
    movsd %xmm1, 8(%rsp)    # smallpres
    
    testq %rdi, %rdi
    jle .L_end
    
    xorq %r12, %r12
    
.L_cell_loop:
    cmpq %rdi, %r12
    jge .L_end
    
    movsd 0(%rdx,%r12,8), %xmm15
    
    movq %r12, %rax
    imulq $7, %rax
    
    xorq %r13, %r13
    
.L_var_loop:
    cmpq $7, %r13
    jge .L_var_end
    
    movq %rax, %r14
    addq %r13, %r14
    
    # Load stencil values with CORRECTED offsets
    movsd 0(%rsi,%r14), %xmm9       # s0
    movsd 7(%rsi,%r14), %xmm10      # s1
    movsd 14(%rsi,%r14), %xmm8      # s2
    movsd 21(%rsi,%r14), %xmm11     # s3
    movsd 28(%rsi,%r14), %xmm12     # s4
    
    # b1 = 13/12 * (s0 - 2*s1 + s2)^2 + 1/4 * (s0 - 4*s1 + 3*s2)^2
    movsd %xmm9, %xmm0
    movsd .LC2(%rip), %xmm1
    mulsd %xmm10, %xmm1
    subsd %xmm1, %xmm0
    addsd %xmm8, %xmm0
    mulsd %xmm0, %xmm0
    movsd .LC13_12(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, %xmm13
    
    movsd %xmm9, %xmm0
    movsd .LC4(%rip), %xmm1
    mulsd %xmm10, %xmm1
    subsd %xmm1, %xmm0
    movsd .LC3(%rip), %xmm1
    mulsd %xmm8, %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm0, %xmm0
    movsd .LC1_4(%rip), %xmm1
    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm13
    
    # b2 = 13/12 * (s1 - 2*s2 + s3)^2 + 1/4 * (s1 - s3)^2
    movsd %xmm10, %xmm0
    movsd .LC2(%rip), %xmm1
    mulsd %xmm8, %xmm1
    subsd %xmm1, %xmm0
    addsd %xmm11, %xmm0
    mulsd %xmm0, %xmm0
    movsd .LC13_12(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, %xmm1
    
    movsd %xmm10, %xmm0
    subsd %xmm11, %xmm0
    mulsd %xmm0, %xmm0
    movsd .LC1_4(%rip), %xmm2
    mulsd %xmm2, %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, %xmm1
    
    # b3 = 13/12 * (s2 - 2*s3 + s4)^2 + 1/4 * (3*s2 - 4*s3 + s4)^2
    movsd %xmm8, %xmm0
    movsd .LC2(%rip), %xmm2
    mulsd %xmm11, %xmm2
    subsd %xmm2, %xmm0
    addsd %xmm12, %xmm0
    mulsd %xmm0, %xmm0
    movsd .LC13_12(%rip), %xmm2
    mulsd %xmm2, %xmm0
    movsd %xmm0, %xmm2
    
    movsd .LC3(%rip), %xmm0
    mulsd %xmm8, %xmm0
    movsd .LC4(%rip), %xmm3
    mulsd %xmm11, %xmm3
    subsd %xmm3, %xmm0
    addsd %xmm12, %xmm0
    mulsd %xmm0, %xmm0
    movsd .LC1_4(%rip), %xmm3
    mulsd %xmm3, %xmm0
    addsd %xmm2, %xmm0
    movsd %xmm0, %xmm2
    
    # tau = |b1 - b3|
    movsd %xmm13, %xmm0
    subsd %xmm2, %xmm0
    andpd .LC_absmask(%rip), %xmm0
    movsd %xmm0, %xmm3
    
    # c1, c2, c3
    movsd .LC1e_36(%rip), %xmm0
    addsd %xmm13, %xmm0
    movsd %xmm3, %xmm4
    divsd %xmm0, %xmm4
    addsd .LC1(%rip), %xmm4
    
    movsd .LC1e_36(%rip), %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm3, %xmm5
    divsd %xmm0, %xmm5
    addsd .LC1(%rip), %xmm5
    
    movsd .LC1e_36(%rip), %xmm0
    addsd %xmm2, %xmm0
    movsd %xmm3, %xmm6
    divsd %xmm0, %xmm6
    addsd .LC1(%rip), %xmm6
    
    # Right face: d = (0.1, 0.6, 0.3)
    movsd .LC0_1(%rip), %xmm0
    mulsd %xmm4, %xmm0
    movsd %xmm0, %xmm7
    
    movsd .LC0_6(%rip), %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, %xmm2
    
    movsd .LC0_3(%rip), %xmm0
    mulsd %xmm6, %xmm0
    movsd %xmm0, %xmm3
    
    movsd %xmm7, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    movsd %xmm0, %xmm14
    
    movsd %xmm7, %xmm0
    divsd %xmm14, %xmm0
    movsd %xmm0, %xmm7
    movsd %xmm2, %xmm0
    divsd %xmm14, %xmm0
    movsd %xmm0, %xmm2
    movsd %xmm3, %xmm0
    divsd %xmm14, %xmm0
    movsd %xmm0, %xmm3
    
    # Right stencil 1: (2*s0 - 7*s1 + 11*s2)/6
    movsd .LC2(%rip), %xmm0
    mulsd %xmm9, %xmm0
    movsd .LC7(%rip), %xmm1
    mulsd %xmm10, %xmm1
    subsd %xmm1, %xmm0
    movsd .LC11(%rip), %xmm1
    mulsd %xmm8, %xmm1
    addsd %xmm1, %xmm0
    divsd .LC6(%rip), %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm0, %xmm1
    
    # Right stencil 2: (-s1 + 5*s2 + 2*s3)/6
    movsd %xmm10, %xmm0
    mulsd .LC_m1(%rip), %xmm0
    movsd .LC5(%rip), %xmm13
    mulsd %xmm8, %xmm13
    addsd %xmm13, %xmm0
    movsd .LC2(%rip), %xmm13
    mulsd %xmm11, %xmm13
    addsd %xmm13, %xmm0
    divsd .LC6(%rip), %xmm0
    mulsd %xmm2, %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, %xmm1
    
    # Right stencil 3: (2*s2 + 5*s3 - s4)/6
    movsd .LC2(%rip), %xmm0
    mulsd %xmm8, %xmm0
    movsd .LC5(%rip), %xmm13
    mulsd %xmm11, %xmm13
    addsd %xmm13, %xmm0
    subsd %xmm12, %xmm0
    divsd .LC6(%rip), %xmm0
    mulsd %xmm3, %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, %xmm1
    
    # Left face: d = (0.3, 0.6, 0.1)
    movsd .LC0_3(%rip), %xmm0
    mulsd %xmm4, %xmm0
    movsd %xmm0, %xmm7
    
    movsd .LC0_6(%rip), %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, %xmm2
    
    movsd .LC0_1(%rip), %xmm0
    mulsd %xmm6, %xmm0
    movsd %xmm0, %xmm3
    
    movsd %xmm7, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    movsd %xmm0, %xmm14
    
    movsd %xmm7, %xmm0
    divsd %xmm14, %xmm0
    movsd %xmm0, %xmm7
    movsd %xmm2, %xmm0
    divsd %xmm14, %xmm0
    movsd %xmm0, %xmm2
    movsd %xmm3, %xmm0
    divsd %xmm14, %xmm0
    movsd %xmm0, %xmm3
    
    # Left stencil 1: (-s0 + 5*s1 + 2*s2)/6
    movsd %xmm9, %xmm0
    mulsd .LC_m1(%rip), %xmm0
    movsd .LC5(%rip), %xmm13
    mulsd %xmm10, %xmm13
    addsd %xmm13, %xmm0
    movsd .LC2(%rip), %xmm13
    mulsd %xmm8, %xmm13
    addsd %xmm13, %xmm0
    divsd .LC6(%rip), %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm0, %xmm4
    
    # Left stencil 2: (2*s1 + 5*s2 - s3)/6
    movsd .LC2(%rip), %xmm0
    mulsd %xmm10, %xmm0
    movsd .LC5(%rip), %xmm13
    mulsd %xmm8, %xmm13
    addsd %xmm13, %xmm0
    subsd %xmm11, %xmm0
    divsd .LC6(%rip), %xmm0
    mulsd %xmm2, %xmm0
    addsd %xmm4, %xmm0
    movsd %xmm0, %xmm4
    
    # Left stencil 3: (11*s2 - 7*s3 + 2*s4)/6
    movsd .LC11(%rip), %xmm0
    mulsd %xmm8, %xmm0
    movsd .LC7(%rip), %xmm13
    mulsd %xmm11, %xmm13
    subsd %xmm13, %xmm0
    movsd .LC2(%rip), %xmm13
    mulsd %xmm12, %xmm13
    addsd %xmm13, %xmm0
    divsd .LC6(%rip), %xmm0
    mulsd %xmm3, %xmm0
    addsd %xmm4, %xmm0
    movsd %xmm0, %xmm4
    
    # Apply flatness blending: r <- f*r + (1-f)*s2, l <- f*l + (1-f)*s2
    movsd %xmm15, %xmm0
    mulsd %xmm1, %xmm0
    movsd .LC1(%rip), %xmm2
    subsd %xmm15, %xmm2
    mulsd %xmm8, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, %xmm1
    
    movsd %xmm15, %xmm0
    mulsd %xmm4, %xmm0
    movsd .LC1(%rip), %xmm2
    subsd %xmm15, %xmm2
    mulsd %xmm8, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, %xmm4
    
    # Monotonicity limiter
    movsd %xmm1, %xmm0
    subsd %xmm8, %xmm0
    movsd %xmm8, %xmm2
    subsd %xmm4, %xmm2
    mulsd %xmm2, %xmm0
    
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm0
    jbe .L_apply_limiter
    jmp .L_limiter_done
    
.L_apply_limiter:
    movsd %xmm8, %xmm1
    movsd %xmm8, %xmm4
    
.L_limiter_done:
    # Store results
    mov %r12, %rax
    imulq $7, %rax
    addq %r13, %rax
    
    movsd %xmm1, (%r8,%rax,8)
    movsd %xmm4, (%rcx,%rax,8)
    
    incq %r13
    jmp .L_var_loop
    
.L_var_end:
    # Constrain density and pressure
    mov %r12, %rax
    imulq $7, %rax
    
    movsd (%rcx,%rax,8), %xmm0
    movsd 0(%rsp), %xmm1
    comisd %xmm1, %xmm0
    jge .L_qm_d_ok
    movsd %xmm1, (%rcx,%rax,8)
.L_qm_d_ok:
    
    movsd (%r8,%rax,8), %xmm0
    movsd 0(%rsp), %xmm1
    comisd %xmm1, %xmm0
    jge .L_qp_d_ok
    movsd %xmm1, (%r8,%rax,8)
.L_qp_d_ok:
    
    movsd 32(%rcx,%rax,8), %xmm0
    movsd 8(%rsp), %xmm1
    comisd %xmm1, %xmm0
    jge .L_qm_p_ok
    movsd %xmm1, 32(%rcx,%rax,8)
.L_qm_p_ok:
    
    movsd 32(%r8,%rax,8), %xmm0
    movsd 8(%rsp), %xmm1
    comisd %xmm1, %xmm0
    jge .L_qp_p_ok
    movsd %xmm1, 32(%r8,%rax,8)
.L_qp_p_ok:
    
    incq %r12
    jmp .L_cell_loop
    
.L_end:
    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.data
.align 8
.LC_m1: .double -1.0
.LC0_1: .double 0.1
.LC0_3: .double 0.3
.LC0_6: .double 0.6
.LC1: .double 1.0
.LC2: .double 2.0
.LC3: .double 3.0
.LC4: .double 4.0
.LC5: .double 5.0
.LC6: .double 6.0
.LC7: .double 7.0
.LC11: .double 11.0
.LC1_4: .double 0.25
.LC13_12: .double 1.08333333333333333333
.LC1e_36: .double 1e-36
.align 16
.LC_absmask: .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
