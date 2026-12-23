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
    
    # Arguments: rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres, rcx=qm, r8=qp
    # Save FP constants
    subq $32, %rsp
    movsd %xmm0, 0(%rsp)    # smalldens
    movsd %xmm1, 8(%rsp)    # smallpres
    
    testq %rdi, %rdi
    jle .L_end
    
    xorq %r12, %r12         # i = 0
    
.L_cell_loop:
    cmpq %rdi, %r12
    jge .L_end
    
    # Load flat[i]
    movsd 0(%rdx,%r12,8), %xmm15
    
    # Calculate base index: 7*i + v
    movq %r12, %rax
    imulq $7, %rax
    
    xorq %r13, %r13         # v = 0
    
.L_var_loop:
    cmpq $7, %r13
    jge .L_var_end
    
    movq %rax, %r14
    addq %r13, %r14         # r14 = 7*i + v
    
    # Load stencil values
    movsd 0(%rsi,%r14), %xmm8       # s2
    movsd -14(%rsi,%r14), %xmm9    # s0
    movsd -7(%rsi,%r14), %xmm10    # s1
    movsd 7(%rsi,%r14), %xmm11     # s3
    movsd 14(%rsi,%r14), %xmm12    # s4
    
    # Compute b1 = 13/12 * (s0 - 2*s1 + s2)^2 + 1/4 * (s0 - 4*s1 + 3*s2)^2
    movsd %xmm9, %xmm0
    movsd .LC2(%rip), %xmm1
    mulsd %xmm10, %xmm1
    subsd %xmm1, %xmm0
    addsd %xmm8, %xmm0
    mulsd %xmm0, %xmm0
    
    movsd .LC13_12(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, %xmm13    # Save first term
    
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
    addsd %xmm0, %xmm13    # xmm13 = b1
    
    # Compute b2 = 13/12 * (s1 - 2*s2 + s3)^2 + 1/4 * (s1 - s3)^2
    movsd %xmm10, %xmm0
    movsd .LC2(%rip), %xmm1
    mulsd %xmm8, %xmm1
    subsd %xmm1, %xmm0
    addsd %xmm11, %xmm0
    mulsd %xmm0, %xmm0
    
    movsd .LC13_12(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, %xmm1     # Save first term
    
    movsd %xmm10, %xmm0
    subsd %xmm11, %xmm0
    mulsd %xmm0, %xmm0
    
    movsd .LC1_4(%rip), %xmm2
    mulsd %xmm2, %xmm0
    addsd %xmm1, %xmm0     # xmm0 = b2
    movsd %xmm0, %xmm1     # xmm1 = b2
    
    # Compute b3 = 13/12 * (s2 - 2*s3 + s4)^2 + 1/4 * (3*s2 - 4*s3 + s4)^2
    movsd %xmm8, %xmm0
    movsd .LC2(%rip), %xmm2
    mulsd %xmm11, %xmm2
    subsd %xmm2, %xmm0
    addsd %xmm12, %xmm0
    mulsd %xmm0, %xmm0
    
    movsd .LC13_12(%rip), %xmm2
    mulsd %xmm2, %xmm0
    movsd %xmm0, %xmm2     # Save first term
    
    movsd .LC3(%rip), %xmm0
    mulsd %xmm8, %xmm0
    movsd .LC4(%rip), %xmm3
    mulsd %xmm11, %xmm3
    subsd %xmm3, %xmm0
    addsd %xmm12, %xmm0
    mulsd %xmm0, %xmm0
    
    movsd .LC1_4(%rip), %xmm3
    mulsd %xmm3, %xmm0
    addsd %xmm2, %xmm0     # xmm0 = b3
    movsd %xmm0, %xmm2     # xmm2 = b3
    
    # Compute tau = |b1 - b3|
    movsd %xmm13, %xmm0
    subsd %xmm2, %xmm0
    pand .LC_absm(%rip), %xmm0
    movsd %xmm0, %xmm3     # xmm3 = tau
    
    # Compute weights c1, c2, c3
    movsd .LC1e_36(%rip), %xmm0
    addsd %xmm13, %xmm0
    movsd %xmm3, %xmm4
    divsd %xmm0, %xmm4
    movsd .LC1(%rip), %xmm0
    addsd %xmm4, %xmm0
    movsd %xmm0, %xmm4     # xmm4 = c1
    
    movsd .LC1e_36(%rip), %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm3, %xmm5
    divsd %xmm0, %xmm5
    movsd .LC1(%rip), %xmm0
    addsd %xmm5, %xmm0
    movsd %xmm0, %xmm5     # xmm5 = c2
    
    movsd .LC1e_36(%rip), %xmm0
    addsd %xmm2, %xmm0
    movsd %xmm3, %xmm6
    divsd %xmm0, %xmm6
    movsd .LC1(%rip), %xmm0
    addsd %xmm6, %xmm0
    movsd %xmm0, %xmm6     # xmm6 = c3
    
    # Right face weights: d = (0.1, 0.6, 0.3)
    movsd .LC0_1(%rip), %xmm0
    mulsd %xmm4, %xmm0
    movsd %xmm0, %xmm7     # a1r
    
    movsd .LC0_6(%rip), %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, %xmm2     # a2r
    
    movsd .LC0_3(%rip), %xmm0
    mulsd %xmm6, %xmm0
    movsd %xmm0, %xmm3     # a3r
    
    movsd %xmm7, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    movsd %xmm0, %xmm14    # sum_r
    
    divsd %xmm14, %xmm7
    divsd %xmm14, %xmm2
    divsd %xmm14, %xmm3
    
    # Right face stencil values
    # (2*s0 - 7*s1 + 11*s2)/6
    movsd .LC2(%rip), %xmm0
    mulsd %xmm9, %xmm0
    movsd .LC7(%rip), %xmm1
    mulsd %xmm10, %xmm1
    subsd %xmm1, %xmm0
    movsd .LC11(%rip), %xmm1
    mulsd %xmm8, %xmm1
    addsd %xmm1, %xmm0
    movsd .LC6(%rip), %xmm1
    divsd %xmm1, %xmm0
    
    mulsd %xmm7, %xmm0
    movsd %xmm0, %xmm1     # First term of r
    
    # (-s1 + 5*s2 + 2*s3)/6
    movsd %xmm10, %xmm0
    movsd .LC1(%rip), %xmm4
    mulsd .LC_m1(%rip), %xmm4
    mulsd %xmm4, %xmm0
    
    movsd .LC5(%rip), %xmm4
    mulsd %xmm8, %xmm4
    addsd %xmm4, %xmm0
    
    movsd .LC2(%rip), %xmm4
    mulsd %xmm11, %xmm4
    addsd %xmm4, %xmm0
    
    movsd .LC6(%rip), %xmm4
    divsd %xmm4, %xmm0
    
    mulsd %xmm2, %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, %xmm1     # Add to r
    
    # (2*s2 + 5*s3 - s4)/6
    movsd .LC2(%rip), %xmm0
    mulsd %xmm8, %xmm0
    movsd .LC5(%rip), %xmm4
    mulsd %xmm11, %xmm4
    addsd %xmm4, %xmm0
    subsd %xmm12, %xmm0
    movsd .LC6(%rip), %xmm4
    divsd %xmm4, %xmm0
    
    mulsd %xmm3, %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, %xmm1     # xmm1 = r
    
    # Left face weights: d = (0.3, 0.6, 0.1)
    movsd .LC0_3(%rip), %xmm0
    mulsd %xmm4, %xmm0     # Wait, need to reload c1
    movsd %xmm4, %xmm0
    movsd .LC0_3(%rip), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, %xmm7     # a1l
    
    movsd %xmm5, %xmm0
    movsd .LC0_6(%rip), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, %xmm2     # a2l
    
    movsd %xmm6, %xmm0
    movsd .LC0_1(%rip), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, %xmm3     # a3l
    
    movsd %xmm7, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    movsd %xmm0, %xmm14    # sum_l
    
    divsd %xmm14, %xmm7
    divsd %xmm14, %xmm2
    divsd %xmm14, %xmm3
    
    # Left face stencil values
    # (-s0 + 5*s1 + 2*s2)/6
    movsd %xmm9, %xmm0
    mulsd .LC_m1(%rip), %xmm0
    movsd .LC5(%rip), %xmm4
    mulsd %xmm10, %xmm4
    addsd %xmm4, %xmm0
    movsd .LC2(%rip), %xmm4
    mulsd %xmm8, %xmm4
    addsd %xmm4, %xmm0
    movsd .LC6(%rip), %xmm4
    divsd %xmm4, %xmm0
    
    mulsd %xmm7, %xmm0
    movsd %xmm0, %xmm4     # First term of l
    
    # (2*s1 + 5*s2 - s3)/6
    movsd .LC2(%rip), %xmm0
    mulsd %xmm10, %xmm0
    movsd .LC5(%rip), %xmm5
    mulsd %xmm8, %xmm5
    addsd %xmm5, %xmm0
    subsd %xmm11, %xmm0
    movsd .LC6(%rip), %xmm5
    divsd %xmm5, %xmm0
    
    mulsd %xmm2, %xmm0
    addsd %xmm4, %xmm0
    movsd %xmm0, %xmm4     # Add to l
    
    # (11*s2 - 7*s3 + 2*s4)/6
    movsd .LC11(%rip), %xmm0
    mulsd %xmm8, %xmm0
    movsd .LC7(%rip), %xmm5
    mulsd %xmm11, %xmm5
    subsd %xmm5, %xmm0
    movsd .LC2(%rip), %xmm5
    mulsd %xmm12, %xmm5
    addsd %xmm5, %xmm0
    movsd .LC6(%rip), %xmm5
    divsd %xmm5, %xmm0
    
    mulsd %xmm3, %xmm0
    addsd %xmm4, %xmm0
    movsd %xmm0, %xmm4     # xmm4 = l
    
    # Apply flatness blending
    movsd %xmm15, %xmm0    # f
    mulsd %xmm1, %xmm0     # f*r
    movsd .LC1(%rip), %xmm2
    subsd %xmm15, %xmm2    # 1-f
    mulsd %xmm8, %xmm2     # (1-f)*s2
    addsd %xmm2, %xmm0
    movsd %xmm0, %xmm1     # xmm1 = r
    
    movsd %xmm15, %xmm0    # f
    mulsd %xmm4, %xmm0     # f*l
    movsd .LC1(%rip), %xmm2
    subsd %xmm15, %xmm2    # 1-f
    mulsd %xmm8, %xmm2     # (1-f)*s2
    addsd %xmm2, %xmm0
    movsd %xmm0, %xmm4     # xmm4 = l
    
    # Apply monotonicity limiter
    movsd %xmm1, %xmm0
    subsd %xmm8, %xmm0     # r - s2
    movsd %xmm8, %xmm2
    subsd %xmm4, %xmm2     # s2 - l
    mulsd %xmm2, %xmm0     # (r-s2)*(s2-l)
    
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm0
    jbe .L_apply_limiter
    jmp .L_limiter_done
    
.L_apply_limiter:
    movsd %xmm8, %xmm1     # r = s2
    movsd %xmm8, %xmm4     # l = s2
    
.L_limiter_done:
    # Store results
    mov %r12, %rax
    imulq $7, %rax
    addq %r13, %rax
    
    movsd %xmm1, (%r8,%rax,8)   # qp[7*i+v]
    movsd %xmm4, (%rcx,%rax,8)  # qm[7*i+v]
    
    incq %r13
    jmp .L_var_loop
    
.L_var_end:
    # Constrain density and pressure
    mov %r12, %rax
    imulq $7, %rax
    
    # Density: qm[7*i+0]
    movsd (%rcx,%rax,8), %xmm0
    movsd 0(%rsp), %xmm1
    comisd %xmm1, %xmm0
    jge .L_qm_dens_ok
    movsd %xmm1, (%rcx,%rax,8)
.L_qm_dens_ok:
    
    # Density: qp[7*i+0]
    movsd (%r8,%rax,8), %xmm0
    movsd 0(%rsp), %xmm1
    comisd %xmm1, %xmm0
    jge .L_qp_dens_ok
    movsd %xmm1, (%r8,%rax,8)
.L_qp_dens_ok:
    
    # Pressure: qm[7*i+4]
    movsd 32(%rcx,%rax,8), %xmm0
    movsd 8(%rsp), %xmm1
    comisd %xmm1, %xmm0
    jge .L_qm_pres_ok
    movsd %xmm1, 32(%rcx,%rax,8)
.L_qm_pres_ok:
    
    # Pressure: qp[7*i+4]
    movsd 32(%r8,%rax,8), %xmm0
    movsd 8(%rsp), %xmm1
    comisd %xmm1, %xmm0
    jge .L_qp_pres_ok
    movsd %xmm1, 32(%r8,%rax,8)
.L_qp_pres_ok:
    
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
.LC_absm: .quad 0x7FFFFFFFFFFFFFFF
