.section .rodata
.align 8
eps_val: .double 1e-36
one: .double 1.0
two: .double 2.0
three: .double 3.0
four: .double 4.0
neg_one: .double -1.0
neg_two: .double -2.0
neg_four: .double -4.0

beta_13_12: .double 1.083333333333333
beta_1_4: .double 0.25

gamma_p: .double 0.1, 0.6, 0.3
gamma_m: .double 0.3, 0.6, 0.1

coeff_p1: .double 0.333333333, -1.166666667, 1.833333333
coeff_p2: .double -0.166666667, 0.833333333, 0.333333333
coeff_p3: .double 0.333333333, 0.833333333, -0.166666667

coeff_m1: .double -0.166666667, 0.833333333, 0.333333333
coeff_m2: .double 0.333333333, 0.833333333, -0.166666667
coeff_m3: .double 1.833333333, -1.166666667, 0.333333333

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
    sub $512, %rsp
    
    # Arguments
    mov %rdi, %r12        # n
    mov %rsi, %r13        # q
    mov %rdx, %r14        # flat
    movsd %xmm0, -8(%rbp) # smalldens
    movsd %xmm1, -16(%rbp) # smallpres
    mov %rcx, %r15        # qm
    mov %r8, %rbx         # qp
    
    xor %r9, %r9          # i = 0 (cell index)
    
.cell_loop:
    cmp %r12, %r9
    jge .cell_loop_end
    
    xor %r10, %r10        # v = 0 (variable index)
    
.var_loop:
    cmp $7, %r10
    jge .var_loop_end
    
    # Calculate base offset for q[7*(i+2)+v]
    mov %r9, %rax
    add $2, %rax          # i+2
    imul $7, %rax
    add %r10, %rax
    shl $3, %rax          # multiply by 8
    
    # Load q_{i-2}, q_{i-1}, q_i, q_{i+1}, q_{i+2}
    movsd -112(%r13,%rax), %xmm0  # q_{i-2}
    movsd -56(%r13,%rax), %xmm1   # q_{i-1}
    movsd (%r13,%rax), %xmm2      # q_i
    movsd 56(%r13,%rax), %xmm3    # q_{i+1}
    movsd 112(%r13,%rax), %xmm4   # q_{i+2}
    
    # Save q_i for later use
    movsd %xmm2, -24(%rbp)
    
    # Calculate P1 = (1/3)*q_{i-2} - (7/6)*q_{i-1} + (11/6)*q_i
    movsd coeff_p1(%rip), %xmm5
    movsd %xmm0, %xmm6
    mulsd %xmm5, %xmm6
    movsd coeff_p1+8(%rip), %xmm5
    movsd %xmm1, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd coeff_p1+16(%rip), %xmm5
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -32(%rbp)  # P1
    
    # Calculate P2 = -(1/6)*q_{i-1} + (5/6)*q_i + (1/3)*q_{i+1}
    movsd coeff_p2(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd %xmm5, %xmm6
    movsd coeff_p2+8(%rip), %xmm5
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd coeff_p2+16(%rip), %xmm5
    movsd %xmm3, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -40(%rbp)  # P2
    
    # Calculate P3 = (1/3)*q_i + (5/6)*q_{i+1} - (1/6)*q_{i+2}
    movsd coeff_p3(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm5, %xmm6
    movsd coeff_p3+8(%rip), %xmm5
    movsd %xmm3, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd coeff_p3+16(%rip), %xmm5
    movsd %xmm4, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -48(%rbp)  # P3
    
    # Calculate M1 = -(1/6)*q_{i-2} + (5/6)*q_{i-1} + (1/3)*q_i
    movsd coeff_m1(%rip), %xmm5
    movsd %xmm0, %xmm6
    mulsd %xmm5, %xmm6
    movsd coeff_m1+8(%rip), %xmm5
    movsd %xmm1, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd coeff_m1+16(%rip), %xmm5
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -56(%rbp)  # M1
    
    # Calculate M2 = (1/3)*q_{i-1} + (5/6)*q_i - (1/6)*q_{i+1}
    movsd coeff_m2(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd %xmm5, %xmm6
    movsd coeff_m2+8(%rip), %xmm5
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd coeff_m2+16(%rip), %xmm5
    movsd %xmm3, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -64(%rbp)  # M2
    
    # Calculate M3 = (11/6)*q_i - (7/6)*q_{i+1} + (1/3)*q_{i+2}
    movsd coeff_m3(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm5, %xmm6
    movsd coeff_m3+8(%rip), %xmm5
    movsd %xmm3, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd coeff_m3+16(%rip), %xmm5
    movsd %xmm4, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -72(%rbp)  # M3
    
    # Calculate beta1 = (13/12)*(q_{i-2}-2*q_{i-1}+q_i)^2 + (1/4)*(q_{i-2}-4*q_{i-1}+3*q_i)^2
    movsd %xmm0, %xmm5
    movsd two(%rip), %xmm6
    movsd %xmm1, %xmm7
    mulsd %xmm6, %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm2, %xmm5     # d = q_{i-2} - 2*q_{i-1} + q_i
    
    movsd %xmm5, %xmm6
    mulsd %xmm6, %xmm6     # d^2
    movsd beta_13_12(%rip), %xmm7
    mulsd %xmm7, %xmm6     # (13/12)*d^2
    
    movsd %xmm0, %xmm5
    movsd four(%rip), %xmm7
    movsd %xmm1, %xmm8
    mulsd %xmm7, %xmm8
    subsd %xmm8, %xmm5
    movsd three(%rip), %xmm7
    movsd %xmm2, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5     # d2 = q_{i-2} - 4*q_{i-1} + 3*q_i
    
    movsd %xmm5, %xmm7
    mulsd %xmm7, %xmm7     # d2^2
    movsd beta_1_4(%rip), %xmm8
    mulsd %xmm8, %xmm7     # (1/4)*d2^2
    addsd %xmm7, %xmm6     # beta1
    movsd %xmm6, -80(%rbp)
    
    # Calculate beta2 = (13/12)*(q_{i-1}-2*q_i+q_{i+1})^2 + (1/4)*(q_{i-1}-q_{i+1})^2
    movsd %xmm1, %xmm5
    movsd two(%rip), %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm6, %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm3, %xmm5     # d = q_{i-1} - 2*q_i + q_{i+1}
    
    movsd %xmm5, %xmm6
    mulsd %xmm6, %xmm6
    movsd beta_13_12(%rip), %xmm7
    mulsd %xmm7, %xmm6
    
    movsd %xmm1, %xmm5
    subsd %xmm3, %xmm5     # d2 = q_{i-1} - q_{i+1}
    movsd %xmm5, %xmm7
    mulsd %xmm7, %xmm7
    movsd beta_1_4(%rip), %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm7, %xmm6     # beta2
    movsd %xmm6, -88(%rbp)
    
    # Calculate beta3 = (13/12)*(q_i-2*q_{i+1}+q_{i+2})^2 + (1/4)*(3*q_i-4*q_{i+1}+q_{i+2})^2
    movsd %xmm2, %xmm5
    movsd two(%rip), %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm6, %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm4, %xmm5     # d = q_i - 2*q_{i+1} + q_{i+2}
    
    movsd %xmm5, %xmm6
    mulsd %xmm6, %xmm6
    movsd beta_13_12(%rip), %xmm7
    mulsd %xmm7, %xmm6
    
    movsd three(%rip), %xmm5
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    movsd four(%rip), %xmm5
    movsd %xmm3, %xmm8
    mulsd %xmm5, %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm4, %xmm7     # d2 = 3*q_i - 4*q_{i+1} + q_{i+2}
    
    movsd %xmm7, %xmm8
    mulsd %xmm8, %xmm8
    movsd beta_1_4(%rip), %xmm5
    mulsd %xmm5, %xmm8
    addsd %xmm8, %xmm6     # beta3
    movsd %xmm6, -96(%rbp)
    
    # Calculate tau5 = |beta1 - beta3|
    movsd -80(%rbp), %xmm5
    movsd -96(%rbp), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm5, %xmm6
    xorpd %xmm7, %xmm7
    comisd %xmm7, %xmm6
    jae .tau5_skip_neg
    movsd neg_one(%rip), %xmm7
    mulsd %xmm7, %xmm5
.tau5_skip_neg:
    movsd %xmm5, -104(%rbp) # tau5
    
    # Calculate weights for right face (+)
    movsd eps_val(%rip), %xmm7
    
    # alpha_1^+ = gamma_1^+ * (1 + tau5 / (beta1 + eps))
    movsd -80(%rbp), %xmm5
    addsd %xmm7, %xmm5
    movsd -104(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd one(%rip), %xmm5
    addsd %xmm6, %xmm5
    movsd gamma_p(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -112(%rbp) # alpha_1^+
    
    # alpha_2^+ = gamma_2^+ * (1 + tau5 / (beta2 + eps))
    movsd -88(%rbp), %xmm5
    addsd %xmm7, %xmm5
    movsd -104(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd one(%rip), %xmm5
    addsd %xmm6, %xmm5
    movsd gamma_p+8(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -120(%rbp) # alpha_2^+
    
    # alpha_3^+ = gamma_3^+ * (1 + tau5 / (beta3 + eps))
    movsd -96(%rbp), %xmm5
    addsd %xmm7, %xmm5
    movsd -104(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd one(%rip), %xmm5
    addsd %xmm6, %xmm5
    movsd gamma_p+16(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -128(%rbp) # alpha_3^+
    
    # Sum alpha^+
    movsd -112(%rbp), %xmm5
    addsd -120(%rbp), %xmm5
    addsd -128(%rbp), %xmm5
    movsd %xmm5, -136(%rbp) # sum_alpha_p
    
    # omega_k^+ = alpha_k^+ / sum
    movsd -112(%rbp), %xmm5
    divsd -136(%rbp), %xmm5
    movsd %xmm5, -144(%rbp) # omega_1^+
    
    movsd -120(%rbp), %xmm5
    divsd -136(%rbp), %xmm5
    movsd %xmm5, -152(%rbp) # omega_2^+
    
    movsd -128(%rbp), %xmm5
    divsd -136(%rbp), %xmm5
    movsd %xmm5, -160(%rbp) # omega_3^+
    
    # u+ = omega_1^+ * P1 + omega_2^+ * P2 + omega_3^+ * P3
    movsd -144(%rbp), %xmm5
    mulsd -32(%rbp), %xmm5
    movsd -152(%rbp), %xmm6
    mulsd -40(%rbp), %xmm6
    addsd %xmm6, %xmm5
    movsd -160(%rbp), %xmm6
    mulsd -48(%rbp), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -168(%rbp) # u+
    
    # Calculate weights for left face (-)
    # alpha_1^- = gamma_1^- * (1 + tau5 / (beta1 + eps))
    movsd -80(%rbp), %xmm5
    addsd %xmm7, %xmm5
    movsd -104(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd one(%rip), %xmm5
    addsd %xmm6, %xmm5
    movsd gamma_m(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -176(%rbp) # alpha_1^-
    
    # alpha_2^- = gamma_2^- * (1 + tau5 / (beta2 + eps))
    movsd -88(%rbp), %xmm5
    addsd %xmm7, %xmm5
    movsd -104(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd one(%rip), %xmm5
    addsd %xmm6, %xmm5
    movsd gamma_m+8(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -184(%rbp) # alpha_2^-
    
    # alpha_3^- = gamma_3^- * (1 + tau5 / (beta3 + eps))
    movsd -96(%rbp), %xmm5
    addsd %xmm7, %xmm5
    movsd -104(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd one(%rip), %xmm5
    addsd %xmm6, %xmm5
    movsd gamma_m+16(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -192(%rbp) # alpha_3^-
    
    # Sum alpha^-
    movsd -176(%rbp), %xmm5
    addsd -184(%rbp), %xmm5
    addsd -192(%rbp), %xmm5
    movsd %xmm5, -200(%rbp) # sum_alpha_m
    
    # omega_k^-
    movsd -176(%rbp), %xmm5
    divsd -200(%rbp), %xmm5
    movsd %xmm5, -208(%rbp) # omega_1^-
    
    movsd -184(%rbp), %xmm5
    divsd -200(%rbp), %xmm5
    movsd %xmm5, -216(%rbp) # omega_2^-
    
    movsd -192(%rbp), %xmm5
    divsd -200(%rbp), %xmm5
    movsd %xmm5, -224(%rbp) # omega_3^-
    
    # u- = omega_1^- * M1 + omega_2^- * M2 + omega_3^- * M3
    movsd -208(%rbp), %xmm5
    mulsd -56(%rbp), %xmm5
    movsd -216(%rbp), %xmm6
    mulsd -64(%rbp), %xmm6
    addsd %xmm6, %xmm5
    movsd -224(%rbp), %xmm6
    mulsd -72(%rbp), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -232(%rbp) # u-
    
    # Apply flatness correction
    movsd -24(%rbp), %xmm0  # q_i
    movsd -168(%rbp), %xmm1 # u+
    movsd -232(%rbp), %xmm2 # u-
    
    movq %r9, %rax
    movsd (%r14,%rax,8), %xmm3  # flat[i]
    
    # Compute (u+ - q_i) * (q_i - u-)
    movsd %xmm1, %xmm4
    subsd %xmm0, %xmm4     # u+ - q_i
    movsd %xmm0, %xmm5
    subsd %xmm2, %xmm5     # q_i - u-
    mulsd %xmm5, %xmm4     # product
    
    xorpd %xmm6, %xmm6
    comisd %xmm6, %xmm4
    ja .no_clamp            # if product > 0, skip clamp
    
    # Clamp: u+ = u- = q_i
    movsd %xmm0, %xmm1
    movsd %xmm0, %xmm2
    
.no_clamp:
    # Apply flatness: if flat[i] == 0, use q_i; if flat[i] == 1, use weighted average
    # u+ = flat[i] * u+ + (1 - flat[i]) * q_i
    movsd %xmm1, %xmm4
    subsd %xmm0, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm0, %xmm4     # u+_new
    movsd %xmm4, -168(%rbp)
    
    # u- = flat[i] * u- + (1 - flat[i]) * q_i
    movsd %xmm2, %xmm4
    subsd %xmm0, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm0, %xmm4     # u-_new
    movsd %xmm4, -232(%rbp)
    
    # Store results in qp and qm
    mov %r9, %rax
    imul $7, %rax
    add %r10, %rax
    shl $3, %rax
    
    movsd -168(%rbp), %xmm0
    movsd %xmm0, (%rbx,%rax)  # qp[7*i+v]
    
    movsd -232(%rbp), %xmm0
    movsd %xmm0, (%r15,%rax)  # qm[7*i+v]
    
    add $1, %r10
    jmp .var_loop
    
.var_loop_end:
    add $1, %r9
    jmp .cell_loop
    
.cell_loop_end:
    # Apply density and pressure clamps
    xor %r9, %r9
    
.clamp_loop:
    cmp %r12, %r9
    jge .clamp_loop_end
    
    # Clamp density in qm and qp (variable 0)
    mov %r9, %rax
    imul $7, %rax
    shl $3, %rax
    
    movsd (%rbx,%rax), %xmm0
    movsd -8(%rbp), %xmm1  # smalldens
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%rbx,%rax)
    
    movsd (%r15,%rax), %xmm0
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%r15,%rax)
    
    # Clamp pressure in qm and qp (variable 4)
    mov %r9, %rax
    imul $7, %rax
    add $4, %rax
    shl $3, %rax
    
    movsd (%rbx,%rax), %xmm0
    movsd -16(%rbp), %xmm1  # smallpres
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%rbx,%rax)
    
    movsd (%r15,%rax), %xmm0
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%r15,%rax)
    
    add $1, %r9
    jmp .clamp_loop
    
.clamp_loop_end:
    add $512, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
