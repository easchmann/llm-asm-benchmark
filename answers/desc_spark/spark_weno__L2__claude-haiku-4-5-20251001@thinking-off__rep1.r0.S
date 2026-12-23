.section .rodata
.align 8
eps_val: .double 1e-36
beta_13_12: .double 1.083333333333333
beta_1_4: .double 0.25
gamma_p: .double 0.1, 0.6, 0.3
gamma_m: .double 0.3, 0.6, 0.1

coeff_p: .double 0.333333333, -1.166666667, 1.833333333
        .double -0.166666667, 0.833333333, 0.333333333
        .double 0.333333333, 0.833333333, -0.166666667

coeff_m: .double -0.166666667, 0.833333333, 0.333333333
        .double 0.333333333, 0.833333333, -0.166666667
        .double 1.833333333, -1.166666667, 0.333333333

.text
.globl spark_weno
.type spark_weno, @function

spark_weno:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $256, %rsp
    
    mov %rdi, %r12        # n
    mov %rsi, %r13        # q
    mov %rdx, %r14        # flat
    movsd %xmm0, -8(%rbp) # smalldens
    movsd %xmm1, -16(%rbp) # smallpres
    mov %rcx, %r15        # qm
    mov %r8, %rbx         # qp
    
    xor %r9, %r9          # i = 0
    
.cell_loop:
    cmp %r9, %r12
    jge .cell_loop_end
    
    xor %r10, %r10        # v = 0
    
.var_loop:
    cmp $7, %r10
    jge .var_loop_end
    
    mov %r9, %rax
    imul $56, %rax        # 7 * 8 bytes per cell
    add %r10, %rax
    shl $3, %rax          # multiply by 8 for offset
    
    movsd (%r13,%rax), %xmm0      # q_i
    movsd -56(%r13,%rax), %xmm1   # q_{i-1}
    movsd -112(%r13,%rax), %xmm2  # q_{i-2}
    movsd 56(%r13,%rax), %xmm3    # q_{i+1}
    movsd 112(%r13,%rax), %xmm4   # q_{i+2}
    
    # Calculate P1, P2, P3 (right face)
    movsd coeff_p(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm5, %xmm6
    movsd coeff_p+8(%rip), %xmm5
    movsd %xmm1, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd coeff_p+16(%rip), %xmm5
    movsd %xmm0, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6   # xmm6 = P1
    
    movsd coeff_p+24(%rip), %xmm5
    movsd %xmm1, %xmm7
    mulsd %xmm5, %xmm7
    movsd coeff_p+32(%rip), %xmm5
    movsd %xmm0, %xmm8
    mulsd %xmm5, %xmm8
    addsd %xmm8, %xmm7
    movsd coeff_p+40(%rip), %xmm5
    movsd %xmm3, %xmm8
    mulsd %xmm5, %xmm8
    addsd %xmm8, %xmm7   # xmm7 = P2
    
    movsd coeff_p+48(%rip), %xmm5
    movsd %xmm0, %xmm8
    mulsd %xmm5, %xmm8
    movsd coeff_p+56(%rip), %xmm5
    movsd %xmm3, %xmm9
    mulsd %xmm5, %xmm9
    addsd %xmm9, %xmm8
    movsd coeff_p+64(%rip), %xmm5
    movsd %xmm4, %xmm9
    mulsd %xmm5, %xmm9
    addsd %xmm9, %xmm8   # xmm8 = P3
    
    # Calculate M1, M2, M3 (left face)
    movsd coeff_m(%rip), %xmm5
    movsd %xmm2, %xmm9
    mulsd %xmm5, %xmm9
    movsd coeff_m+8(%rip), %xmm5
    movsd %xmm1, %xmm10
    mulsd %xmm5, %xmm10
    addsd %xmm10, %xmm9
    movsd coeff_m+16(%rip), %xmm5
    movsd %xmm0, %xmm10
    mulsd %xmm5, %xmm10
    addsd %xmm10, %xmm9   # xmm9 = M1
    
    movsd coeff_m+24(%rip), %xmm5
    movsd %xmm1, %xmm10
    mulsd %xmm5, %xmm10
    movsd coeff_m+32(%rip), %xmm5
    movsd %xmm0, %xmm11
    mulsd %xmm5, %xmm11
    addsd %xmm11, %xmm10
    movsd coeff_m+40(%rip), %xmm5
    movsd %xmm3, %xmm11
    mulsd %xmm5, %xmm11
    addsd %xmm11, %xmm10  # xmm10 = M2
    
    movsd coeff_m+48(%rip), %xmm5
    movsd %xmm0, %xmm11
    mulsd %xmm5, %xmm11
    movsd coeff_m+56(%rip), %xmm5
    movsd %xmm3, %xmm12
    mulsd %xmm5, %xmm12
    addsd %xmm12, %xmm11
    movsd coeff_m+64(%rip), %xmm5
    movsd %xmm4, %xmm12
    mulsd %xmm5, %xmm12
    addsd %xmm12, %xmm11  # xmm11 = M3
    
    # Calculate beta smoothness indicators
    movsd %xmm2, %xmm12
    addsd %xmm0, %xmm12
    mulsd $2.0, %xmm1
    subsd %xmm1, %xmm12   # d1 = q_{i-2} - 2*q_{i-1} + q_i
    movsd %xmm12, %xmm13
    mulsd %xmm13, %xmm13
    movsd beta_13_12(%rip), %xmm14
    mulsd %xmm14, %xmm13  # 13/12 * d1^2
    
    movsd %xmm2, %xmm14
    mulsd $-4.0, %xmm14
    addsd %xmm1, %xmm14
    movsd %xmm0, %xmm15
    mulsd $3.0, %xmm15
    addsd %xmm15, %xmm14  # d1b = q_{i-2} - 4*q_{i-1} + 3*q_i
    movsd %xmm14, %xmm15
    mulsd %xmm15, %xmm15
    movsd beta_1_4(%rip), %xmm5
    mulsd %xmm5, %xmm15
    addsd %xmm15, %xmm13  # xmm13 = beta1
    
    # beta2
    movsd %xmm1, %xmm14
    addsd %xmm3, %xmm14
    mulsd $2.0, %xmm0
    subsd %xmm0, %xmm14   # d2 = q_{i-1} - 2*q_i + q_{i+1}
    movsd %xmm14, %xmm15
    mulsd %xmm15, %xmm15
    movsd beta_13_12(%rip), %xmm5
    mulsd %xmm5, %xmm15
    
    movsd %xmm1, %xmm5
    subsd %xmm3, %xmm5    # d2b = q_{i-1} - q_{i+1}
    movsd %xmm5, %xmm7
    mulsd %xmm7, %xmm7
    movsd beta_1_4(%rip), %xmm5
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm15   # xmm15 = beta2
    
    # beta3
    movsd %xmm0, %xmm14
    addsd %xmm4, %xmm14
    mulsd $2.0, %xmm3
    subsd %xmm3, %xmm14   # d3 = q_i - 2*q_{i+1} + q_{i+2}
    movsd %xmm14, %xmm5
    mulsd %xmm5, %xmm5
    movsd beta_13_12(%rip), %xmm7
    mulsd %xmm7, %xmm5
    
    movsd %xmm0, %xmm7
    mulsd $3.0, %xmm7
    movsd %xmm3, %xmm10
    mulsd $-4.0, %xmm10
    addsd %xmm10, %xmm7
    addsd %xmm4, %xmm7   # d3b = 3*q_i - 4*q_{i+1} + q_{i+2}
    movsd %xmm7, %xmm10
    mulsd %xmm10, %xmm10
    movsd beta_1_4(%rip), %xmm11
    mulsd %xmm11, %xmm10
    addsd %xmm10, %xmm5   # xmm5 = beta3
    
    # tau5 = |beta1 - beta3|
    movsd %xmm13, %xmm7
    subsd %xmm5, %xmm7
    movsd %xmm7, %xmm10
    comisd $0.0, %xmm10
    jge .tau5_positive
    mulsd $-1.0, %xmm7
.tau5_positive:           # xmm7 = tau5
    
    # Calculate weights
    movsd eps_val(%rip), %xmm10
    
    # alpha_1^+ = gamma_1^+ * (1 + tau5 / (beta1 + eps))
    movsd %xmm13, %xmm11
    addsd %xmm10, %xmm11
    movsd %xmm7, %xmm12
    divsd %xmm11, %xmm12
    addsd $1.0, %xmm12
    movsd gamma_p(%rip), %xmm11
    mulsd %xmm11, %xmm12  # xmm12 = alpha_1^+
    
    # alpha_2^+ = gamma_2^+ * (1 + tau5 / (beta2 + eps))
    movsd %xmm15, %xmm11
    addsd %xmm10, %xmm11
    movsd %xmm7, %xmm13
    divsd %xmm11, %xmm13
    addsd $1.0, %xmm13
    movsd gamma_p+8(%rip), %xmm11
    mulsd %xmm11, %xmm13  # xmm13 = alpha_2^+
    
    # alpha_3^+ = gamma_3^+ * (1 + tau5 / (beta3 + eps))
    movsd %xmm5, %xmm11
    addsd %xmm10, %xmm11
    movsd %xmm7, %xmm14
    divsd %xmm11, %xmm14
    addsd $1.0, %xmm14
    movsd gamma_p+16(%rip), %xmm11
    mulsd %xmm11, %xmm14  # xmm14 = alpha_3^+
    
    # Sum of alphas
    movsd %xmm12, %xmm11
    addsd %xmm13, %xmm11
    addsd %xmm14, %xmm11  # xmm11 = sum alpha^+
    
    # omega_k^+ = alpha_k^+ / sum
    movsd %xmm12, %xmm9
    divsd %xmm11, %xmm9   # xmm9 = omega_1^+
    movsd %xmm13, %xmm12
    divsd %xmm11, %xmm12  # xmm12 = omega_2^+
    movsd %xmm14, %xmm13
    divsd %xmm11, %xmm13  # xmm13 = omega_3^+
    
    # Compute u+ = omega_1^+ * P1 + omega_2^+ * P2 + omega_3^+ * P3
    movsd %xmm6, %xmm11
    mulsd %xmm9, %xmm11
    movsd %xmm7, %xmm14
    mulsd %xmm12, %xmm14
    addsd %xmm14, %xmm11
    movsd %xmm8, %xmm14
    mulsd %xmm13, %xmm14
    addsd %xmm14, %xmm11  # xmm11 = sum_k omega_k^+ P_k
    
    # Similar for minus weights (alpha^-, omega^-)
    movsd gamma_m(%rip), %xmm12
    movsd %xmm13, %xmm14
    addsd %xmm10, %xmm14
    movsd %xmm7, %xmm15
    divsd %xmm14, %xmm15
    addsd $1.0, %xmm15
    mulsd %xmm12, %xmm15  # xmm15 = alpha_1^-
    
    movsd gamma_m+8(%rip), %xmm12
    movsd %xmm5, %xmm14
    addsd %xmm10, %xmm14
    movsd %xmm7, %xmm13
    divsd %xmm14, %xmm13
    addsd $1.0, %xmm13
    mulsd %xmm12, %xmm13  # xmm13 = alpha_2^-
    
    movsd gamma_m+16(%rip), %xmm12
    movsd %xmm13, %xmm14
    addsd %xmm10, %xmm14
    movsd %xmm7, %xmm5
    divsd %xmm14, %xmm5
    addsd $1.0, %xmm5
    mulsd %xmm12, %xmm5   # xmm5 = alpha_3^-
    
    # Sum minus
    movsd %xmm15, %xmm12
    addsd %xmm13, %xmm12
    addsd %xmm5, %xmm12   # xmm12 = sum alpha^-
    
    # omega^-
    movsd %xmm15, %xmm14
    divsd %xmm12, %xmm14  # omega_1^-
    movsd %xmm13, %xmm9
    divsd %xmm12, %xmm9   # omega_2^-
    movsd %xmm5, %xmm13
    divsd %xmm12, %xmm13  # omega_3^-
    
    # u- (store temp results)
    movsd -224(%rbp), %xmm5  # Temp storage start
    movsd %xmm14, %xmm5
    
    add $1, %r10
    jmp .var_loop
    
.var_loop_end:
    add $1, %r9
    jmp .cell_loop
    
.cell_loop_end:
    add $256, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
