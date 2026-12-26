.section .rodata
const_0_25:         .double 0.25
const_13_12:        .double 1.0833333333333333
const_neg_1_6:      .double -0.16666666666666666
const_2_6:          .double 0.33333333333333333
const_5_6:          .double 0.83333333333333333
const_neg_7_6:      .double -1.16666666666666667
const_11_6:         .double 1.83333333333333333
const_0_1:          .double 0.1
const_0_3:          .double 0.3
const_0_6:          .double 0.6
const_1_0:          .double 1.0
const_1e36:         .double 1e-36

.text
.globl spark_weno
spark_weno:
    # Arguments:
    # %rdi = n, %rsi = q, %rdx = flat
    # %xmm0 = smalldens, %xmm1 = smallpres
    # %rcx = qm, %r8 = qp
    
    subq $128, %rsp
    
    # Save callee-saved register
    movq %r12, 96(%rsp)
    
    movsd %xmm0, (%rsp)         # smalldens
    movsd %xmm1, 8(%rsp)        # smallpres
    movq %r8, %r10              # r10 = qp
    movq %rcx, %r9              # r9 = qm
    
    xorq %r11, %r11             # i = 0
.cell_loop:
    cmpq %rdi, %r11
    jge .done_cells
    
    movsd (%rdx, %r11, 8), %xmm15  # xmm15 = f = flat[i]
    
    xorq %r12, %r12             # v = 0
.var_loop:
    cmpq $7, %r12
    jge .var_done
    
    # Compute base address: rsi + (7*i + v)*8
    movq %r11, %rax
    imulq $7, %rax
    addq %r12, %rax
    imulq $8, %rax
    addq %rsi, %rax
    
    # Load s0-s4
    movsd (%rax), %xmm2         # s0
    movsd 56(%rax), %xmm3       # s1
    movsd 112(%rax), %xmm4      # s2
    movsd 168(%rax), %xmm5      # s3
    movsd 224(%rax), %xmm6      # s4
    
    # Save s2 for later (monotonicity check)
    movsd %xmm4, 16(%rsp)
    
    # Compute b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
    movsd %xmm2, %xmm7
    subsd %xmm3, %xmm7
    subsd %xmm3, %xmm7
    addsd %xmm4, %xmm7          # xmm7 = t = s0-2*s1+s2
    
    movsd %xmm2, %xmm8
    subsd %xmm3, %xmm8
    subsd %xmm3, %xmm8
    subsd %xmm3, %xmm8
    subsd %xmm3, %xmm8
    movsd %xmm4, %xmm9
    addsd %xmm4, %xmm9
    addsd %xmm4, %xmm9
    addsd %xmm9, %xmm8          # xmm8 = u = s0-4*s1+3*s2
    
    movsd %xmm7, %xmm9
    mulsd %xmm7, %xmm9
    mulsd const_13_12(%rip), %xmm9
    movsd %xmm8, %xmm10
    mulsd %xmm8, %xmm10
    mulsd const_0_25(%rip), %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm9, 24(%rsp)       # b1
    
    # Compute b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
    movsd %xmm3, %xmm7
    subsd %xmm4, %xmm7
    subsd %xmm4, %xmm7
    addsd %xmm5, %xmm7          # xmm7 = t = s1-2*s2+s3
    
    movsd %xmm3, %xmm8
    subsd %xmm5, %xmm8          # xmm8 = u = s1-s3
    
    movsd %xmm7, %xmm9
    mulsd %xmm7, %xmm9
    mulsd const_13_12(%rip), %xmm9
    movsd %xmm8, %xmm10
    mulsd %xmm8, %xmm10
    mulsd const_0_25(%rip), %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm9, 32(%rsp)       # b2
    
    # Compute b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
    movsd %xmm4, %xmm7
    subsd %xmm5, %xmm7
    subsd %xmm5, %xmm7
    addsd %xmm6, %xmm7          # xmm7 = t = s2-2*s3+s4
    
    movsd %xmm4, %xmm8
    addsd %xmm4, %xmm8
    addsd %xmm4, %xmm8
    movsd %xmm5, %xmm9
    addsd %xmm5, %xmm9
    addsd %xmm5, %xmm9
    addsd %xmm5, %xmm9
    subsd %xmm9, %xmm8
    addsd %xmm6, %xmm8          # xmm8 = u = 3*s2-4*s3+s4
    
    movsd %xmm7, %xmm9
    mulsd %xmm7, %xmm9
    mulsd const_13_12(%rip), %xmm9
    movsd %xmm8, %xmm10
    mulsd %xmm8, %xmm10
    mulsd const_0_25(%rip), %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm9, 40(%rsp)       # b3
    
    # Compute tau = |b1 - b3|
    movsd 24(%rsp), %xmm7       # b1
    movsd 40(%rsp), %xmm8       # b3
    subsd %xmm8, %xmm7
    xorpd %xmm9, %xmm9
    comisd %xmm9, %xmm7
    jae .tau_positive
    xorpd %xmm10, %xmm10
    subsd %xmm7, %xmm10
    movsd %xmm10, %xmm7
.tau_positive:
    movsd %xmm7, 48(%rsp)       # tau
    
    # Update b1, b2, b3 with weight formula: b = 1 + tau/(b + 1e-36)
    movsd 24(%rsp), %xmm7
    addsd const_1e36(%rip), %xmm7
    movsd 48(%rsp), %xmm8
    divsd %xmm7, %xmm8
    addsd const_1_0(%rip), %xmm8
    movsd %xmm8, 24(%rsp)
    
    movsd 32(%rsp), %xmm7
    addsd const_1e36(%rip), %xmm7
    movsd 48(%rsp), %xmm8
    divsd %xmm7, %xmm8
    addsd const_1_0(%rip), %xmm8
    movsd %xmm8, 32(%rsp)
    
    movsd 40(%rsp), %xmm7
    addsd const_1e36(%rip), %xmm7
    movsd 48(%rsp), %xmm8
    divsd %xmm7, %xmm8
    addsd const_1_0(%rip), %xmm8
    movsd %xmm8, 40(%rsp)
    
    # Compute a1, a2, a3 for up and their sum
    movsd 24(%rsp), %xmm7
    mulsd const_0_1(%rip), %xmm7
    movsd 32(%rsp), %xmm8
    mulsd const_0_6(%rip), %xmm8
    movsd 40(%rsp), %xmm9
    mulsd const_0_3(%rip), %xmm9
    movsd %xmm7, %xmm10
    addsd %xmm8, %xmm10
    addsd %xmm9, %xmm10
    movsd %xmm10, 56(%rsp)      # sum for up
    
    # Compute inv = 1 / sum
    movsd const_1_0(%rip), %xmm11
    divsd 56(%rsp), %xmm11
    movsd %xmm11, 64(%rsp)      # inv for up
    
    # Compute up stencil
    # a1 * (2/6*s0 - 7/6*s1 + 11/6*s2)
    movsd %xmm2, %xmm10
    mulsd const_2_6(%rip), %xmm10
    movsd %xmm3, %xmm11
    mulsd const_neg_7_6(%rip), %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm4, %xmm11
    mulsd const_11_6(%rip), %xmm11
    addsd %xmm11, %xmm10
    mulsd %xmm7, %xmm10         # multiply by a1
    
    # a2 * (-1/6*s1 + 5/6*s2 + 2/6*s3)
    movsd %xmm3, %xmm11
    mulsd const_neg_1_6(%rip), %xmm11
    movsd %xmm4, %xmm12
    mulsd const_5_6(%rip), %xmm12
    addsd %xmm12, %xmm11
    movsd %xmm5, %xmm12
    mulsd const_2_6(%rip), %xmm12
    addsd %xmm12, %xmm11
    mulsd %xmm8, %xmm11         # multiply by a2
    addsd %xmm11, %xmm10
    
    # a3 * (2/6*s2 + 5/6*s3 - 1/6*s4)
    movsd %xmm4, %xmm11
    mulsd const_2_6(%rip), %xmm11
    movsd %xmm5, %xmm12
    mulsd const_5_6(%rip), %xmm12
    addsd %xmm12, %xmm11
    movsd %xmm6, %xmm12
    mulsd const_neg_1_6(%rip), %xmm12
    addsd %xmm12, %xmm11
    mulsd %xmm9, %xmm11         # multiply by a3
    addsd %xmm11, %xmm10
    
    # Multiply by inv
    mulsd 64(%rsp), %xmm10
    
    # Blend: up = f*up + (1-f)*s2
    movsd %xmm15, %xmm11        # f
    movsd %xmm10, %xmm12
    mulsd %xmm11, %xmm12
    movsd const_1_0(%rip), %xmm13
    subsd %xmm11, %xmm13
    mulsd %xmm4, %xmm13         # s2
    addsd %xmm13, %xmm12
    movsd %xmm12, 72(%rsp)      # up
    
    # Compute a1, a2, a3 for um (different coefficients)
    movsd 24(%rsp), %xmm7
    mulsd const_0_3(%rip), %xmm7
    movsd 32(%rsp), %xmm8
    mulsd const_0_6(%rip), %xmm8
    movsd 40(%rsp), %xmm9
    mulsd const_0_1(%rip), %xmm9
    movsd %xmm7, %xmm10
    addsd %xmm8, %xmm10
    addsd %xmm9, %xmm10
    
    # Compute inv for um = 1 / sum
    movsd const_1_0(%rip), %xmm11
    divsd %xmm10, %xmm11
    
    # Compute um stencil
    # a1 * (-1/6*s0 + 5/6*s1 + 2/6*s2)
    movsd %xmm2, %xmm10
    mulsd const_neg_1_6(%rip), %xmm10
    movsd %xmm3, %xmm12
    mulsd const_5_6(%rip), %xmm12
    addsd %xmm12, %xmm10
    movsd %xmm4, %xmm12
    mulsd const_2_6(%rip), %xmm12
    addsd %xmm12, %xmm10
    mulsd %xmm7, %xmm10         # multiply by a1
    
    # a2 * (2/6*s1 + 5/6*s2 - 1/6*s3)
    movsd %xmm3, %xmm12
    mulsd const_2_6(%rip), %xmm12
    movsd %xmm4, %xmm13
    mulsd const_5_6(%rip), %xmm13
    addsd %xmm13, %xmm12
    movsd %xmm5, %xmm13
    mulsd const_neg_1_6(%rip), %xmm13
    addsd %xmm13, %xmm12
    mulsd %xmm8, %xmm12         # multiply by a2
    addsd %xmm12, %xmm10
    
    # a3 * (11/6*s2 - 7/6*s3 + 2/6*s4)
    movsd %xmm4, %xmm12
    mulsd const_11_6(%rip), %xmm12
    movsd %xmm5, %xmm13
    mulsd const_neg_7_6(%rip), %xmm13
    addsd %xmm13, %xmm12
    movsd %xmm6, %xmm13
    mulsd const_2_6(%rip), %xmm13
    addsd %xmm13, %xmm12
    mulsd %xmm9, %xmm12         # multiply by a3
    addsd %xmm12, %xmm10
    
    # Multiply by inv
    mulsd %xmm11, %xmm10
    
    # Blend: um = f*um + (1-f)*s2
    movsd %xmm15, %xmm11        # f
    movsd %xmm10, %xmm12
    mulsd %xmm11, %xmm12
    movsd const_1_0(%rip), %xmm13
    subsd %xmm11, %xmm13
    mulsd %xmm4, %xmm13         # s2
    addsd %xmm13, %xmm12
    movsd %xmm12, 80(%rsp)      # um
    
    # Monotonicity constraint: if (up-s2)*(s2-um) <= 0 then up=s2, um=s2
    movsd 72(%rsp), %xmm7       # up
    movsd 16(%rsp), %xmm8       # s2
    movsd 80(%rsp), %xmm9       # um
    
    subsd %xmm8, %xmm7
    movsd %xmm8, %xmm10
    subsd %xmm9, %xmm10
    mulsd %xmm10, %xmm7
    
    xorpd %xmm11, %xmm11
    comisd %xmm11, %xmm7
    ja .mono_ok
    
    # Apply constraint
    movsd %xmm8, 72(%rsp)       # up = s2
    movsd %xmm8, 80(%rsp)       # um = s2
    
.mono_ok:
    # Store qp[7*i+v] = up and qm[7*i+v] = um
    movq %r11, %rax
    imulq $7, %rax
    addq %r12, %rax
    imulq $8, %rax
    
    movsd 72(%rsp), %xmm10
    movsd %xmm10, (%r10, %rax)
    movsd 80(%rsp), %xmm10
    movsd %xmm10, (%r9, %rax)
    
    incq %r12
    jmp .var_loop
    
.var_done:
    # Enforce minimum density and pressure
    movq %r11, %rax
    imulq $7, %rax
    imulq $8, %rax              # Multiply by 8 to get byte offset
    
    # qp[7*i + DENS]
    movsd (%r10, %rax), %xmm10
    movsd (%rsp), %xmm11
    comisd %xmm11, %xmm10
    jge .qp_dens_ok
    movsd %xmm11, (%r10, %rax)
.qp_dens_ok:
    
    # qp[7*i + PRES]
    movsd 32(%r10, %rax), %xmm10
    movsd 8(%rsp), %xmm11
    comisd %xmm11, %xmm10
    jge .qp_pres_ok
    movsd %xmm11, 32(%r10, %rax)
.qp_pres_ok:
    
    # qm[7*i + DENS]
    movsd (%r9, %rax), %xmm10
    movsd (%rsp), %xmm11
    comisd %xmm11, %xmm10
    jge .qm_dens_ok
    movsd %xmm11, (%r9, %rax)
.qm_dens_ok:
    
    # qm[7*i + PRES]
    movsd 32(%r9, %rax), %xmm10
    movsd 8(%rsp), %xmm11
    comisd %xmm11, %xmm10
    jge .qm_pres_ok
    movsd %xmm11, 32(%r9, %rax)
.qm_pres_ok:
    
    incq %r11
    jmp .cell_loop
    
.done_cells:
    # Restore callee-saved register
    movq 96(%rsp), %r12
    
    addq $128, %rsp
    ret
