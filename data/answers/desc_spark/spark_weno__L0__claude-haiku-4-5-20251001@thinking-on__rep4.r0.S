.globl spark_weno
.text

spark_weno:
    # rdi = n
    # rsi = q
    # rdx = flat
    # xmm0 = smalldens
    # xmm1 = smallpres
    # r8 = qm
    # r9 = qp
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $64, %rsp
    
    # Stack layout (relative to rbp):
    # [rbp-48] = smalldens
    # [rbp-56] = smallpres
    # [rbp-64] = b1
    # [rbp-72] = b2
    # [rbp-80] = b3
    # [rbp-88] = tau
    # [rbp-96] = up
    # [rbp-104] = um (extends beyond allocated, but we'll manage)
    
    movsd %xmm0, -48(%rbp)
    movsd %xmm1, -56(%rbp)
    
    xor %r13, %r13          # i = 0
    
.L_i_loop:
    cmp %r12, %r13
    jge .L_i_done
    cmp %rdi, %r13
    jge .L_i_done
    
    movsd (%rdx, %r13, 8), %xmm2   # flat[i]
    
    xor %r14, %r14          # v = 0
    
.L_v_loop:
    cmp $7, %r14
    jge .L_v_done
    
    # Compute base offset: 56*i + 8*v in q array
    mov %r13, %rax
    imul $56, %rax
    mov %r14, %rbx
    shl $3, %rbx
    add %rbx, %rax
    
    # Load s0, s1, s2, s3, s4
    movsd (%rsi, %rax), %xmm3      # s0
    movsd 56(%rsi, %rax), %xmm4    # s1
    movsd 112(%rsi, %rax), %xmm5   # s2
    movsd 168(%rsi, %rax), %xmm6   # s3
    movsd 224(%rsi, %rax), %xmm7   # s4
    
    # Compute b1: t = s0 - 2*s1 + s2
    movsd %xmm3, %xmm10
    mulsd .LC_2(%rip), %xmm4
    subsd %xmm4, %xmm10
    addsd %xmm5, %xmm10            # xmm10 = t
    
    # Reload s1 for u computation
    movsd 56(%rsi, %rax), %xmm4
    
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
    movsd %xmm12, -64(%rbp)
    
    # Compute b2: t = s1 - 2*s2 + s3
    movsd %xmm4, %xmm10
    movsd %xmm5, %xmm12
    mulsd .LC_2(%rip), %xmm12
    subsd %xmm12, %xmm10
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
    movsd %xmm12, -72(%rbp)
    
    # Compute b3: t = s2 - 2*s3 + s4
    movsd %xmm5, %xmm10
    movsd %xmm6, %xmm12
    mulsd .LC_2(%rip), %xmm12
    subsd %xmm12, %xmm10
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
    movsd %xmm12, -80(%rbp)
    
    # tau = |b1 - b3|
    movsd -64(%rbp), %xmm10
    movsd -80(%rbp), %xmm11
    subsd %xmm11, %xmm10
    xorpd %xmm11, %xmm11
    comisd %xmm11, %xmm10
    jae .L_tau_sign
    xorpd .LC_neg1(%rip), %xmm10
.L_tau_sign:
    movsd %xmm10, -88(%rbp)
    
    # Normalize b values
    movsd -64(%rbp), %xmm10
    addsd .LC_1e36(%rip), %xmm10
    movsd -88(%rbp), %xmm11
    divsd %xmm10, %xmm11
    addsd .LC_1(%rip), %xmm11
    movsd %xmm11, -64(%rbp)
    
    movsd -72(%rbp), %xmm10
    addsd .LC_1e36(%rip), %xmm10
    movsd -88(%rbp), %xmm11
    divsd %xmm10, %xmm11
    addsd .LC_1(%rip), %xmm11
    movsd %xmm11, -72(%rbp)
    
    movsd -80(%rbp), %xmm10
    addsd .LC_1e36(%rip), %xmm10
    movsd -88(%rbp), %xmm11
    divsd %xmm10, %xmm11
    addsd .LC_1(%rip), %xmm11
    movsd %xmm11, -80(%rbp)
    
    # Compute up
    movsd -64(%rbp), %xmm8
    mulsd .LC_0_1(%rip), %xmm8     # a1
    movsd -72(%rbp), %xmm9
    mulsd .LC_0_6(%rip), %xmm9     # a2
    movsd -80(%rbp), %xmm10
    mulsd .LC_0_3(%rip), %xmm10    # a3
    
    movsd %xmm8, %xmm11
    addsd %xmm9, %xmm11
    addsd %xmm10, %xmm11           # a1+a2+a3
    movsd .LC_1(%rip), %xmm12
    divsd %xmm11, %xmm12           # inv
    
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
    subsd %xmm13, %xmm14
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
    movsd %xmm13, -96(%rbp)
    
    # Compute um
    movsd -64(%rbp), %xmm8
    mulsd .LC_0_3(%rip), %xmm8     # a1
    movsd -72(%rbp), %xmm9
    mulsd .LC_0_6(%rip), %xmm9     # a2
    movsd -80(%rbp), %xmm10
    mulsd .LC_0_1(%rip), %xmm10    # a3
    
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
    movsd %xmm11, -104(%rbp)
    
    # Monotonicity check
    movsd -96(%rbp), %xmm8
    subsd %xmm5, %xmm8             # up - s2
    movsd %xmm5, %xmm9
    movsd -104(%rbp), %xmm10
    subsd %xmm10, %xmm9            # s2 - um
    mulsd %xmm9, %xmm8
    xorpd %xmm9, %xmm9
    comisd %xmm9, %xmm8
    ja .L_mono_ok
    
    movsd %xmm5, -96(%rbp)
    movsd %xmm5, -104(%rbp)
    
.L_mono_ok:
    # Write values to qm and qp
    mov %r13, %r10
    imul $7, %r10
    add %r14, %r10
    shl $3, %r10
    
    movsd -96(%rbp), %xmm8
    movsd %xmm8, (%r9, %r10)
    movsd -104(%rbp), %xmm8
    movsd %xmm8, (%r8, %r10)
    
    inc %r14
    jmp .L_v_loop
    
.L_v_done:
    # Clip density and pressure
    mov %r13, %r10
    imul $7, %r10
    shl $3, %r10
    
    # qp[7*i + 0] density
    movsd (%r9, %r10), %xmm8
    movsd -48(%rbp), %xmm9
    comisd %xmm9, %xmm8
    jae .L_qp_d_ok
    movsd %xmm9, (%r9, %r10)
.L_qp_d_ok:
    
    # qp[7*i + 4] pressure
    movsd 32(%r9, %r10), %xmm8
    movsd -56(%rbp), %xmm9
    comisd %xmm9, %xmm8
    jae .L_qp_p_ok
    movsd %xmm9, 32(%r9, %r10)
.L_qp_p_ok:
    
    # qm[7*i + 0] density
    movsd (%r8, %r10), %xmm8
    movsd -48(%rbp), %xmm9
    comisd %xmm9, %xmm8
    jae .L_qm_d_ok
    movsd %xmm9, (%r8, %r10)
.L_qm_d_ok:
    
    # qm[7*i + 4] pressure
    movsd 32(%r8, %r10), %xmm8
    movsd -56(%rbp), %xmm9
    comisd %xmm9, %xmm8
    jae .L_qm_p_ok
    movsd %xmm9, 32(%r8, %r10)
.L_qm_p_ok:
    
    inc %r13
    jmp .L_i_loop
    
.L_i_done:
    add $64, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.LC_1:      .double 1.0
.LC_2:      .double 2.0
.LC_3:      .double 3.0
.LC_4:      .double 4.0
.LC_0_1:    .double 0.1
.LC_0_3:    .double 0.3
.LC_0_6:    .double 0.6
.LC_0_25:   .double 0.25
.LC_1_6:    .double 0.16666666666666666
.LC_2_6:    .double 0.33333333333333331
.LC_5_6:    .double 0.83333333333333337
.LC_7_6:    .double 1.16666666666666663
.LC_11_6:   .double 1.83333333333333337
.LC_13_12:  .double 1.08333333333333333
.LC_1e36:   .double 1e-36
.LC_neg1:   .double -1.0
