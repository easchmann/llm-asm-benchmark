.globl spark_weno
.text

spark_weno:
    # rdi = n
    # rsi = q
    # rdx = flat
    # xmm0 = smalldens (in xmm0 per calling convention)
    # xmm1 = smallpres (in xmm1 per calling convention)
    # r8 = qm
    # r9 = qp
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $112, %rsp           # Allocate 112 bytes for local variables
    
    # Stack layout (relative to rbp):
    # [rbp-16] = smalldens
    # [rbp-24] = smallpres
    # [rbp-32] = b1
    # [rbp-40] = b2
    # [rbp-48] = b3
    # [rbp-56] = tau
    # [rbp-64] = up
    # [rbp-72] = um
    
    movsd %xmm0, -16(%rbp)
    movsd %xmm1, -24(%rbp)
    
    xor %r13, %r13          # i = 0
    
.L_i_loop:
    cmp %rdi, %r13
    jge .L_i_done
    
    movsd (%rdx, %r13, 8), %xmm2   # flat[i]
    
    xor %r14, %r14          # v = 0
    
.L_v_loop:
    cmp $7, %r14
    jge .L_v_done
    
    # Compute base offset: 56*i + 8*v in q array (byte offset to q[7*i+v])
    mov %r13, %rax
    imul $56, %rax
    mov %r14, %rbx
    shl $3, %rbx
    add %rbx, %rax
    
    # Load s0, s1, s2, s3, s4
    movsd (%rsi, %rax), %xmm3      # s0 = q[7*i+v]
    movsd 56(%rsi, %rax), %xmm4    # s1 = q[7*(i+1)+v]
    movsd 112(%rsi, %rax), %xmm5   # s2 = q[7*(i+2)+v]
    movsd 168(%rsi, %rax), %xmm6   # s3 = q[7*(i+3)+v]
    movsd 224(%rsi, %rax), %xmm7   # s4 = q[7*(i+4)+v]
    
    # Compute b1: t = s0 - 2*s1 + s2
    movsd %xmm3, %xmm10
    movsd %xmm4, %xmm11
    mulsd .LC_2(%rip), %xmm11
    subsd %xmm11, %xmm10
    addsd %xmm5, %xmm10            # xmm10 = t
    
    # u = s0 - 4*s1 + 3*s2
    movsd %xmm3, %xmm11
    movsd %xmm4, %xmm12
    mulsd .LC_4(%rip), %xmm12
    subsd %xmm12, %xmm11
    movsd %xmm5, %xmm12
    mulsd .LC_3(%rip), %xmm12
    addsd %xmm12, %xmm11           # xmm11 = u
    
    # b1 = 13/12 * t*t + 0.25 * u*u
    movsd %xmm10, %xmm12
    mulsd %xmm12, %xmm12
    mulsd .LC_13_12(%rip), %xmm12
    movsd %xmm11, %xmm13
    mulsd %xmm13, %xmm13
    mulsd .LC_0_25(%rip), %xmm13
    addsd %xmm13, %xmm12
    movsd %xmm12, -32(%rbp)
    
    # Compute b2: t = s1 - 2*s2 + s3
    movsd %xmm4, %xmm10
    movsd %xmm5, %xmm11
    mulsd .LC_2(%rip), %xmm11
    subsd %xmm11, %xmm10
    addsd %xmm6, %xmm10
    
    # u = s1 - s3
    movsd %xmm4, %xmm11
    subsd %xmm6, %xmm11
    
    # b2 = 13/12 * t*t + 0.25 * u*u
    movsd %xmm10, %xmm12
    mulsd %xmm12, %xmm12
    mulsd .LC_13_12(%rip), %xmm12
    movsd %xmm11, %xmm13
    mulsd %xmm13, %xmm13
    mulsd .LC_0_25(%rip), %xmm13
    addsd %xmm13, %xmm12
    movsd %xmm12, -40(%rbp)
    
    # Compute b3: t = s2 - 2*s3 + s4
    movsd %xmm5, %xmm10
    movsd %xmm6, %xmm11
    mulsd .LC_2(%rip), %xmm11
    subsd %xmm11, %xmm10
    addsd %xmm7, %xmm10
    
    # u = 3*s2 - 4*s3 + s4
    movsd %xmm5, %xmm11
    mulsd .LC_3(%rip), %xmm11
    movsd %xmm6, %xmm12
    mulsd .LC_4(%rip), %xmm12
    subsd %xmm12, %xmm11
    addsd %xmm7, %xmm11
    
    # b3 = 13/12 * t*t + 0.25 * u*u
    movsd %xmm10, %xmm12
    mulsd %xmm12, %xmm12
    mulsd .LC_13_12(%rip), %xmm12
    movsd %xmm11, %xmm13
    mulsd %xmm13, %xmm13
    mulsd .LC_0_25(%rip), %xmm13
    addsd %xmm13, %xmm12
    movsd %xmm12, -48(%rbp)
    
    # tau = |b1 - b3|
    movsd -32(%rbp), %xmm10
    movsd -48(%rbp), %xmm11
    subsd %xmm11, %xmm10
    xorpd %xmm11, %xmm11
    comisd %xmm11, %xmm10
    jae .L_tau_pos
    # Negate by multiplying by -1.0
    movsd .LC_minus_one(%rip), %xmm11
    mulsd %xmm11, %xmm10
.L_tau_pos:
    movsd %xmm10, -56(%rbp)
    
    # Normalize b values: b_i = 1 + tau / (b_i + 1e-36)
    movsd -32(%rbp), %xmm10
    addsd .LC_1e_minus_36(%rip), %xmm10
    movsd -56(%rbp), %xmm11
    divsd %xmm10, %xmm11
    addsd .LC_1(%rip), %xmm11
    movsd %xmm11, -32(%rbp)
    
    movsd -40(%rbp), %xmm10
    addsd .LC_1e_minus_36(%rip), %xmm10
    movsd -56(%rbp), %xmm11
    divsd %xmm10, %xmm11
    addsd .LC_1(%rip), %xmm11
    movsd %xmm11, -40(%rbp)
    
    movsd -48(%rbp), %xmm10
    addsd .LC_1e_minus_36(%rip), %xmm10
    movsd -56(%rbp), %xmm11
    divsd %xmm10, %xmm11
    addsd .LC_1(%rip), %xmm11
    movsd %xmm11, -48(%rbp)
    
    # Compute up
    movsd -32(%rbp), %xmm8
    mulsd .LC_0_1(%rip), %xmm8     # a1 = 0.1 * b1
    movsd -40(%rbp), %xmm9
    mulsd .LC_0_6(%rip), %xmm9     # a2 = 0.6 * b2
    movsd -48(%rbp), %xmm10
    mulsd .LC_0_3(%rip), %xmm10    # a3 = 0.3 * b3
    
    movsd %xmm8, %xmm11
    addsd %xmm9, %xmm11
    addsd %xmm10, %xmm11           # a1+a2+a3
    movsd .LC_1(%rip), %xmm12
    divsd %xmm11, %xmm12           # inv = 1 / (a1+a2+a3)
    
    # First stencil: 2/6*s0 - 7/6*s1 + 11/6*s2
    movsd %xmm3, %xmm11
    mulsd .LC_2_6(%rip), %xmm11
    movsd %xmm4, %xmm13
    mulsd .LC_7_6(%rip), %xmm13
    subsd %xmm13, %xmm11
    movsd %xmm5, %xmm13
    mulsd .LC_11_6(%rip), %xmm13
    addsd %xmm13, %xmm11
    mulsd %xmm8, %xmm11            # *a1
    
    # Second stencil: -1/6*s1 + 5/6*s2 + 2/6*s3
    movsd %xmm4, %xmm13
    mulsd .LC_1_6(%rip), %xmm13
    xorpd %xmm14, %xmm14
    subsd %xmm13, %xmm14           # -1/6*s1
    movsd %xmm5, %xmm13
    mulsd .LC_5_6(%rip), %xmm13
    addsd %xmm13, %xmm14
    movsd %xmm6, %xmm13
    mulsd .LC_2_6(%rip), %xmm13
    addsd %xmm13, %xmm14
    mulsd %xmm9, %xmm14            # *a2
    addsd %xmm14, %xmm11
    
    # Third stencil: 2/6*s2 + 5/6*s3 - 1/6*s4
    movsd %xmm5, %xmm13
    mulsd .LC_2_6(%rip), %xmm13
    movsd %xmm6, %xmm14
    mulsd .LC_5_6(%rip), %xmm14
    addsd %xmm14, %xmm13
    movsd %xmm7, %xmm14
    mulsd .LC_1_6(%rip), %xmm14
    subsd %xmm14, %xmm13
    mulsd %xmm10, %xmm13           # *a3
    addsd %xmm13, %xmm11
    
    mulsd %xmm12, %xmm11           # *inv
    
    # up = f * up + (1-f) * s2
    movsd %xmm11, %xmm13
    mulsd %xmm2, %xmm13
    movsd .LC_1(%rip), %xmm14
    subsd %xmm2, %xmm14
    mulsd %xmm5, %xmm14
    addsd %xmm14, %xmm13
    movsd %xmm13, -64(%rbp)
    
    # Compute um
    movsd -32(%rbp), %xmm8
    mulsd .LC_0_3(%rip), %xmm8     # a1 = 0.3 * b1
    movsd -40(%rbp), %xmm9
    mulsd .LC_0_6(%rip), %xmm9     # a2 = 0.6 * b2
    movsd -48(%rbp), %xmm10
    mulsd .LC_0_1(%rip), %xmm10    # a3 = 0.1 * b3
    
    movsd %xmm8, %xmm11
    addsd %xmm9, %xmm11
    addsd %xmm10, %xmm11           # a1+a2+a3
    movsd .LC_1(%rip), %xmm12
    divsd %xmm11, %xmm12           # inv
    
    # First stencil: -1/6*s0 + 5/6*s1 + 2/6*s2
    movsd %xmm3, %xmm11
    mulsd .LC_1_6(%rip), %xmm11
    xorpd %xmm13, %xmm13
    subsd %xmm11, %xmm13
    movsd %xmm4, %xmm11
    mulsd .LC_5_6(%rip), %xmm11
    addsd %xmm11, %xmm13
    movsd %xmm5, %xmm11
    mulsd .LC_2_6(%rip), %xmm11
    addsd %xmm11, %xmm13
    mulsd %xmm8, %xmm13            # *a1
    
    # Second stencil: 2/6*s1 + 5/6*s2 - 1/6*s3
    movsd %xmm4, %xmm11
    mulsd .LC_2_6(%rip), %xmm11
    movsd %xmm5, %xmm14
    mulsd .LC_5_6(%rip), %xmm14
    addsd %xmm14, %xmm11
    movsd %xmm6, %xmm14
    mulsd .LC_1_6(%rip), %xmm14
    subsd %xmm14, %xmm11
    mulsd %xmm9, %xmm11            # *a2
    addsd %xmm11, %xmm13
    
    # Third stencil: 11/6*s2 - 7/6*s3 + 2/6*s4
    movsd %xmm5, %xmm11
    mulsd .LC_11_6(%rip), %xmm11
    movsd %xmm6, %xmm14
    mulsd .LC_7_6(%rip), %xmm14
    subsd %xmm14, %xmm11
    movsd %xmm7, %xmm14
    mulsd .LC_2_6(%rip), %xmm14
    addsd %xmm14, %xmm11
    mulsd %xmm10, %xmm11           # *a3
    addsd %xmm11, %xmm13
    
    mulsd %xmm12, %xmm13           # *inv
    
    # um = f * um + (1-f) * s2
    movsd %xmm13, %xmm11
    mulsd %xmm2, %xmm11
    movsd .LC_1(%rip), %xmm14
    subsd %xmm2, %xmm14
    mulsd %xmm5, %xmm14
    addsd %xmm14, %xmm11
    movsd %xmm11, -72(%rbp)
    
    # Monotonicity check: if ((up - s2) * (s2 - um) <= 0.0)
    movsd -64(%rbp), %xmm8
    subsd %xmm5, %xmm8             # up - s2
    movsd %xmm5, %xmm9
    movsd -72(%rbp), %xmm10
    subsd %xmm10, %xmm9            # s2 - um
    mulsd %xmm9, %xmm8             # (up - s2) * (s2 - um)
    xorpd %xmm9, %xmm9
    comisd %xmm9, %xmm8
    ja .L_mono_ok                  # jump if product > 0
    
    movsd %xmm5, -64(%rbp)         # up = s2
    movsd %xmm5, -72(%rbp)         # um = s2
    
.L_mono_ok:
    # Write values to qm and qp
    mov %r13, %r10
    imul $7, %r10
    add %r14, %r10
    shl $3, %r10                   # r10 = 8*(7*i + v)
    
    movsd -64(%rbp), %xmm8
    movsd %xmm8, (%r9, %r10)       # qp[7*i + v] = up
    movsd -72(%rbp), %xmm8
    movsd %xmm8, (%r8, %r10)       # qm[7*i + v] = um
    
    inc %r14
    jmp .L_v_loop
    
.L_v_done:
    # Clip density and pressure
    mov %r13, %r10
    imul $7, %r10
    shl $3, %r10                   # r10 = 8*(7*i)
    
    # qp[7*i + 0] density
    movsd (%r9, %r10), %xmm8
    movsd -16(%rbp), %xmm9
    comisd %xmm9, %xmm8
    jae .L_qp_d_ok
    movsd %xmm9, (%r9, %r10)
.L_qp_d_ok:
    
    # qp[7*i + 4] pressure
    movsd 32(%r9, %r10), %xmm8
    movsd -24(%rbp), %xmm9
    comisd %xmm9, %xmm8
    jae .L_qp_p_ok
    movsd %xmm9, 32(%r9, %r10)
.L_qp_p_ok:
    
    # qm[7*i + 0] density
    movsd (%r8, %r10), %xmm8
    movsd -16(%rbp), %xmm9
    comisd %xmm9, %xmm8
    jae .L_qm_d_ok
    movsd %xmm9, (%r8, %r10)
.L_qm_d_ok:
    
    # qm[7*i + 4] pressure
    movsd 32(%r8, %r10), %xmm8
    movsd -24(%rbp), %xmm9
    comisd %xmm9, %xmm8
    jae .L_qm_p_ok
    movsd %xmm9, 32(%r8, %r10)
.L_qm_p_ok:
    
    inc %r13
    jmp .L_i_loop
    
.L_i_done:
    add $112, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.LC_1:              .double 1.0
.LC_2:              .double 2.0
.LC_3:              .double 3.0
.LC_4:              .double 4.0
.LC_0_1:            .double 0.1
.LC_0_3:            .double 0.3
.LC_0_6:            .double 0.6
.LC_0_25:           .double 0.25
.LC_1_6:            .double 0.16666666666666666
.LC_2_6:            .double 0.33333333333333331
.LC_5_6:            .double 0.83333333333333337
.LC_7_6:            .double 1.16666666666666663
.LC_11_6:           .double 1.83333333333333337
.LC_13_12:          .double 1.08333333333333333
.LC_1e_minus_36:    .double 1e-36
.LC_minus_one:      .double -1.0
