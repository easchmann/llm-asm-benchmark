.section .rodata
.align 8

const_2: .double 2.0
const_5: .double 5.0
const_7: .double 7.0
const_11: .double 11.0
const_13_12: .double 1.08333333333333333
const_0_25: .double 0.25
const_1_6: .double 0.16666666666666667
const_1e_neg_36: .double 1e-36
const_0_1: .double 0.1
const_0_3: .double 0.3
const_0_6: .double 0.6
const_1: .double 1.0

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
    subq $160, %rsp
    
    movq %rdi, %r12          # r12 = n
    movq %rsi, %r13          # r13 = q pointer
    movq %rdx, %r14          # r14 = flat pointer
    movsd %xmm0, 0(%rsp)     # smalldens
    movsd %xmm1, 8(%rsp)     # smallpres
    movq %r8, %r15           # r15 = qm pointer
    movq %r9, %rbx           # rbx = qp pointer
    
    xorq %r9, %r9            # r9 = i (cell index)
    
.L_i_loop:
    cmpq %r12, %r9
    jge .L_i_loop_end
    
    # Get flat[i]
    movsd (%r14, %r9, 8), %xmm15
    
    xorq %r10, %r10          # r10 = v (variable index)
    
.L_v_loop:
    cmpq $7, %r10
    jge .L_v_loop_end
    
    # Load stencil values: s0, s1, s2, s3, s4
    movq %r9, %rax
    imulq $7, %rax           # rax = 7*i
    addq %r10, %rax          # rax = 7*i + v
    shlq $3, %rax            # rax *= 8 (byte offset)
    
    movsd (%r13, %rax), %xmm2              # s0 = q[7*i + v]
    movsd 56(%r13, %rax), %xmm3            # s1 = q[7*(i+1) + v]
    movsd 112(%r13, %rax), %xmm4           # s2 = q[7*(i+2) + v]
    movsd 168(%r13, %rax), %xmm5           # s3 = q[7*(i+3) + v]
    movsd 224(%r13, %rax), %xmm6           # s4 = q[7*(i+4) + v]
    
    # Compute smoothness measure b1
    movapd %xmm2, %xmm7
    subsd %xmm3, %xmm7
    subsd %xmm3, %xmm7
    addsd %xmm4, %xmm7     # s0 - 2*s1 + s2
    movapd %xmm7, %xmm8
    mulsd %xmm7, %xmm8     # (s0 - 2*s1 + s2)^2
    mulsd const_13_12(%rip), %xmm8
    
    movapd %xmm2, %xmm7
    subsd %xmm3, %xmm7
    subsd %xmm3, %xmm7
    subsd %xmm3, %xmm7
    subsd %xmm3, %xmm7
    addsd %xmm4, %xmm7
    addsd %xmm4, %xmm7
    addsd %xmm4, %xmm7     # s0 - 4*s1 + 3*s2
    movapd %xmm7, %xmm9
    mulsd %xmm7, %xmm9     # (s0 - 4*s1 + 3*s2)^2
    mulsd const_0_25(%rip), %xmm9
    
    addsd %xmm9, %xmm8     # b1
    movsd %xmm8, 16(%rsp)
    
    # Compute smoothness measure b2
    movapd %xmm3, %xmm7
    subsd %xmm4, %xmm7
    subsd %xmm4, %xmm7
    addsd %xmm5, %xmm7     # s1 - 2*s2 + s3
    movapd %xmm7, %xmm8
    mulsd %xmm7, %xmm8     # (s1 - 2*s2 + s3)^2
    mulsd const_13_12(%rip), %xmm8
    
    movapd %xmm3, %xmm7
    subsd %xmm5, %xmm7     # s1 - s3
    movapd %xmm7, %xmm9
    mulsd %xmm7, %xmm9     # (s1 - s3)^2
    mulsd const_0_25(%rip), %xmm9
    
    addsd %xmm9, %xmm8     # b2
    movsd %xmm8, 24(%rsp)
    
    # Compute smoothness measure b3
    movapd %xmm4, %xmm7
    subsd %xmm5, %xmm7
    subsd %xmm5, %xmm7
    addsd %xmm6, %xmm7     # s2 - 2*s3 + s4
    movapd %xmm7, %xmm8
    mulsd %xmm7, %xmm8     # (s2 - 2*s3 + s4)^2
    mulsd const_13_12(%rip), %xmm8
    
    movapd %xmm4, %xmm7
    addsd %xmm4, %xmm7
    addsd %xmm4, %xmm7
    subsd %xmm5, %xmm7
    subsd %xmm5, %xmm7
    subsd %xmm5, %xmm7
    subsd %xmm5, %xmm7
    addsd %xmm6, %xmm7     # 3*s2 - 4*s3 + s4
    movapd %xmm7, %xmm9
    mulsd %xmm7, %xmm9     # (3*s2 - 4*s3 + s4)^2
    mulsd const_0_25(%rip), %xmm9
    
    addsd %xmm9, %xmm8     # b3
    movsd %xmm8, 32(%rsp)
    
    # Compute tau = |b1 - b3|
    movsd 16(%rsp), %xmm7
    movsd 32(%rsp), %xmm8
    subsd %xmm8, %xmm7      # b1 - b3
    xorpd %xmm8, %xmm8
    comisd %xmm8, %xmm7
    jae .L_tau_positive
    # negate: -(b1 - b3)
    xorpd %xmm8, %xmm8
    subsd %xmm7, %xmm8
    movapd %xmm8, %xmm7
.L_tau_positive:
    movsd %xmm7, 40(%rsp)
    
    # Compute weights c1, c2, c3
    movsd 16(%rsp), %xmm7
    addsd const_1e_neg_36(%rip), %xmm7
    movsd 40(%rsp), %xmm8
    divsd %xmm7, %xmm8
    addsd const_1(%rip), %xmm8
    movsd %xmm8, 48(%rsp)  # c1
    
    movsd 24(%rsp), %xmm7
    addsd const_1e_neg_36(%rip), %xmm7
    movsd 40(%rsp), %xmm8
    divsd %xmm7, %xmm8
    addsd const_1(%rip), %xmm8
    movsd %xmm8, 56(%rsp)  # c2
    
    movsd 32(%rsp), %xmm7
    addsd const_1e_neg_36(%rip), %xmm7
    movsd 40(%rsp), %xmm8
    divsd %xmm7, %xmm8
    addsd const_1(%rip), %xmm8
    movsd %xmm8, 64(%rsp)  # c3
    
    # Compute right face value
    # cand1 = (2*s0 - 7*s1 + 11*s2) / 6
    movapd %xmm2, %xmm7
    mulsd const_2(%rip), %xmm7
    movapd %xmm3, %xmm8
    mulsd const_7(%rip), %xmm8
    subsd %xmm8, %xmm7
    movapd %xmm4, %xmm8
    mulsd const_11(%rip), %xmm8
    addsd %xmm8, %xmm7
    mulsd const_1_6(%rip), %xmm7
    movsd %xmm7, 72(%rsp)
    
    # cand2 = (-s1 + 5*s2 + 2*s3) / 6
    xorpd %xmm7, %xmm7
    subsd %xmm3, %xmm7      # -s1
    movapd %xmm4, %xmm8
    mulsd const_5(%rip), %xmm8
    addsd %xmm8, %xmm7
    movapd %xmm5, %xmm8
    mulsd const_2(%rip), %xmm8
    addsd %xmm8, %xmm7
    mulsd const_1_6(%rip), %xmm7
    movsd %xmm7, 80(%rsp)
    
    # cand3 = (2*s2 + 5*s3 - s4) / 6
    movapd %xmm4, %xmm7
    mulsd const_2(%rip), %xmm7
    movapd %xmm5, %xmm8
    mulsd const_5(%rip), %xmm8
    addsd %xmm8, %xmm7
    subsd %xmm6, %xmm7
    mulsd const_1_6(%rip), %xmm7
    movsd %xmm7, 88(%rsp)
    
    # Weighted sum for right face
    movsd 48(%rsp), %xmm7  # c1
    mulsd const_0_1(%rip), %xmm7
    movsd 56(%rsp), %xmm8  # c2
    mulsd const_0_6(%rip), %xmm8
    movsd 64(%rsp), %xmm9  # c3
    mulsd const_0_3(%rip), %xmm9
    
    movapd %xmm7, %xmm10
    addsd %xmm8, %xmm10
    addsd %xmm9, %xmm10      # sum of weights
    
    movsd 72(%rsp), %xmm7
    mulsd 48(%rsp), %xmm7
    mulsd const_0_1(%rip), %xmm7
    movsd 80(%rsp), %xmm8
    mulsd 56(%rsp), %xmm8
    mulsd const_0_6(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd 88(%rsp), %xmm8
    mulsd 64(%rsp), %xmm8
    mulsd const_0_3(%rip), %xmm8
    addsd %xmm8, %xmm7
    divsd %xmm10, %xmm7
    movsd %xmm7, 96(%rsp)  # right (unblended)
    
    # Compute left face value
    # cand1 = (-s0 + 5*s1 + 2*s2) / 6
    xorpd %xmm7, %xmm7
    subsd %xmm2, %xmm7      # -s0
    movapd %xmm3, %xmm8
    mulsd const_5(%rip), %xmm8
    addsd %xmm8, %xmm7
    movapd %xmm4, %xmm8
    mulsd const_2(%rip), %xmm8
    addsd %xmm8, %xmm7
    mulsd const_1_6(%rip), %xmm7
    movsd %xmm7, 72(%rsp)
    
    # cand2 = (2*s1 + 5*s2 - s3) / 6
    movapd %xmm3, %xmm7
    mulsd const_2(%rip), %xmm7
    movapd %xmm4, %xmm8
    mulsd const_5(%rip), %xmm8
    addsd %xmm8, %xmm7
    subsd %xmm5, %xmm7
    mulsd const_1_6(%rip), %xmm7
    movsd %xmm7, 80(%rsp)
    
    # cand3 = (11*s2 - 7*s3 + 2*s4) / 6
    movapd %xmm4, %xmm7
    mulsd const_11(%rip), %xmm7
    movapd %xmm5, %xmm8
    mulsd const_7(%rip), %xmm8
    subsd %xmm8, %xmm7
    movapd %xmm6, %xmm8
    mulsd const_2(%rip), %xmm8
    addsd %xmm8, %xmm7
    mulsd const_1_6(%rip), %xmm7
    movsd %xmm7, 88(%rsp)
    
    # Weighted sum for left face
    movsd 48(%rsp), %xmm7  # c1
    mulsd const_0_3(%rip), %xmm7
    movsd 56(%rsp), %xmm8  # c2
    mulsd const_0_6(%rip), %xmm8
    movsd 64(%rsp), %xmm9  # c3
    mulsd const_0_1(%rip), %xmm9
    
    movapd %xmm7, %xmm10
    addsd %xmm8, %xmm10
    addsd %xmm9, %xmm10      # sum of weights
    
    movsd 72(%rsp), %xmm7
    mulsd 48(%rsp), %xmm7
    mulsd const_0_3(%rip), %xmm7
    movsd 80(%rsp), %xmm8
    mulsd 56(%rsp), %xmm8
    mulsd const_0_6(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd 88(%rsp), %xmm8
    mulsd 64(%rsp), %xmm8
    mulsd const_0_1(%rip), %xmm8
    addsd %xmm8, %xmm7
    divsd %xmm10, %xmm7
    movsd %xmm7, 104(%rsp)  # left (unblended)
    
    # Apply flat blending
    movsd 96(%rsp), %xmm7   # right
    movsd %xmm15, %xmm8     # flat[i]
    movsd const_1(%rip), %xmm9
    subsd %xmm8, %xmm9      # 1 - flat[i]
    mulsd %xmm8, %xmm7      # right * flat[i]
    movapd %xmm4, %xmm10    # s2
    mulsd %xmm9, %xmm10     # s2 * (1 - flat[i])
    addsd %xmm10, %xmm7     # blended right
    
    movsd 104(%rsp), %xmm11  # left
    mulsd %xmm8, %xmm11      # left * flat[i]
    movapd %xmm4, %xmm10
    mulsd %xmm9, %xmm10      # s2 * (1 - flat[i])
    addsd %xmm10, %xmm11     # blended left
    
    # Apply monotonicity constraint
    movapd %xmm7, %xmm12
    subsd %xmm4, %xmm12     # right - s2
    movapd %xmm4, %xmm13
    subsd %xmm11, %xmm13    # s2 - left
    mulsd %xmm13, %xmm12    # (right - s2) * (s2 - left)
    xorpd %xmm13, %xmm13
    comisd %xmm13, %xmm12
    ja .L_not_monotonic
    movapd %xmm4, %xmm7     # right = s2
    movapd %xmm4, %xmm11    # left = s2
    
.L_not_monotonic:
    # Store left and right values
    movsd %xmm7, 96(%rsp)   # final right
    movsd %xmm11, 104(%rsp) # final left
    
    # Write to output arrays
    movq %r9, %rax
    imulq $7, %rax
    addq %r10, %rax
    shlq $3, %rax
    
    movsd 104(%rsp), %xmm7
    movsd %xmm7, (%r15, %rax)  # qm[7*i + v] = left
    
    movsd 96(%rsp), %xmm7
    movsd %xmm7, (%rbx, %rax)  # qp[7*i + v] = right
    
    incq %r10
    jmp .L_v_loop
    
.L_v_loop_end:
    # Apply density and pressure floors
    movq %r9, %rax
    imulq $7, %rax
    shlq $3, %rax
    
    # qm density floor
    movsd 0(%rsp), %xmm7     # smalldens
    movsd (%r15, %rax), %xmm8
    comisd %xmm8, %xmm7
    jbe .L_qm_dens_ok
    movsd %xmm7, (%r15, %rax)
.L_qm_dens_ok:
    
    # qp density floor
    movsd 0(%rsp), %xmm7
    movsd (%rbx, %rax), %xmm8
    comisd %xmm8, %xmm7
    jbe .L_qp_dens_ok
    movsd %xmm7, (%rbx, %rax)
.L_qp_dens_ok:
    
    # qm pressure floor (variable 4)
    movq %r9, %rax
    imulq $7, %rax
    addq $4, %rax
    shlq $3, %rax
    
    movsd 8(%rsp), %xmm7
    movsd (%r15, %rax), %xmm8
    comisd %xmm8, %xmm7
    jbe .L_qm_pres_ok
    movsd %xmm7, (%r15, %rax)
.L_qm_pres_ok:
    
    # qp pressure floor
    movsd 8(%rsp), %xmm7
    movsd (%rbx, %rax), %xmm8
    comisd %xmm8, %xmm7
    jbe .L_qp_pres_ok
    movsd %xmm7, (%rbx, %rax)
.L_qp_pres_ok:
    
    incq %r9
    jmp .L_i_loop
    
.L_i_loop_end:
    addq $160, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
