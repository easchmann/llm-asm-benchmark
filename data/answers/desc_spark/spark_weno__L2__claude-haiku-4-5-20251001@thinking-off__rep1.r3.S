.section .rodata
.align 8
eps_val: .double 1e-36
one: .double 1.0
two: .double 2.0
three: .double 3.0
four: .double 4.0
neg_one: .double -1.0

beta_13_12: .double 1.0833333333333333
beta_1_4: .double 0.25

gamma_p: .double 0.1, 0.6, 0.3
gamma_m: .double 0.3, 0.6, 0.1

coeff_p1: .double 0.33333333333333331, -1.1666666666666667, 1.8333333333333333
coeff_p2: .double -0.16666666666666666, 0.83333333333333337, 0.33333333333333331
coeff_p3: .double 0.33333333333333331, 0.83333333333333337, -0.16666666666666666

coeff_m1: .double -0.16666666666666666, 0.83333333333333337, 0.33333333333333331
coeff_m2: .double 0.33333333333333331, 0.83333333333333337, -0.16666666666666666
coeff_m3: .double 1.8333333333333333, -1.1666666666666667, 0.33333333333333331

.text
.globl spark_weno
.type spark_weno, @function

spark_weno:
    push %rbp
    mov %rsp, %rbp
    sub $256, %rsp
    
    # Arguments (System V x86-64 calling convention)
    # rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres, rcx = qm, r8 = qp
    
    mov %rdi, -8(%rbp)         # n
    mov %rsi, -16(%rbp)        # q
    mov %rdx, -24(%rbp)        # flat
    movsd %xmm0, -32(%rbp)     # smalldens
    movsd %xmm1, -40(%rbp)     # smallpres
    mov %rcx, -48(%rbp)        # qm
    mov %r8, -56(%rbp)         # qp
    
    xor %rax, %rax             # i = 0
    
.cell_loop:
    cmp -8(%rbp), %rax
    jge .cell_loop_end
    
    xor %rcx, %rcx             # v = 0
    
.var_loop:
    cmp $7, %rcx
    jge .var_loop_end
    
    # Calculate base offset for q[7*(i+2)+v]
    mov %rax, %rdx
    add $2, %rdx
    imul $56, %rdx             # 7*8 = 56
    add %rcx, %rdx
    shl $3, %rdx
    
    mov -16(%rbp), %rsi        # q pointer
    
    # Load q_{i-2}, q_{i-1}, q_i, q_{i+1}, q_{i+2}
    movsd -112(%rsi,%rdx), %xmm2  # q_{i-2}
    movsd -56(%rsi,%rdx), %xmm3   # q_{i-1}
    movsd (%rsi,%rdx), %xmm4      # q_i
    movsd 56(%rsi,%rdx), %xmm5    # q_{i+1}
    movsd 112(%rsi,%rdx), %xmm6   # q_{i+2}
    
    # Calculate P1, P2, P3
    # P1 = (1/3)*q_{i-2} - (7/6)*q_{i-1} + (11/6)*q_i
    movsd coeff_p1(%rip), %xmm0
    mulsd %xmm2, %xmm0
    movsd coeff_p1+8(%rip), %xmm1
    movsd %xmm3, %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm7, %xmm0
    movsd coeff_p1+16(%rip), %xmm1
    movsd %xmm4, %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm7, %xmm0
    movsd %xmm0, -64(%rbp)     # P1
    
    # P2 = -(1/6)*q_{i-1} + (5/6)*q_i + (1/3)*q_{i+1}
    movsd coeff_p2(%rip), %xmm0
    mulsd %xmm3, %xmm0
    movsd coeff_p2+8(%rip), %xmm1
    movsd %xmm4, %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm7, %xmm0
    movsd coeff_p2+16(%rip), %xmm1
    movsd %xmm5, %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm7, %xmm0
    movsd %xmm0, -72(%rbp)     # P2
    
    # P3 = (1/3)*q_i + (5/6)*q_{i+1} - (1/6)*q_{i+2}
    movsd coeff_p3(%rip), %xmm0
    mulsd %xmm4, %xmm0
    movsd coeff_p3+8(%rip), %xmm1
    movsd %xmm5, %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm7, %xmm0
    movsd coeff_p3+16(%rip), %xmm1
    movsd %xmm6, %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm7, %xmm0
    movsd %xmm0, -80(%rbp)     # P3
    
    # Calculate M1, M2, M3
    # M1 = -(1/6)*q_{i-2} + (5/6)*q_{i-1} + (1/3)*q_i
    movsd coeff_m1(%rip), %xmm0
    mulsd %xmm2, %xmm0
    movsd coeff_m1+8(%rip), %xmm1
    movsd %xmm3, %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm7, %xmm0
    movsd coeff_m1+16(%rip), %xmm1
    movsd %xmm4, %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm7, %xmm0
    movsd %xmm0, -88(%rbp)     # M1
    
    # M2 = (1/3)*q_{i-1} + (5/6)*q_i - (1/6)*q_{i+1}
    movsd coeff_m2(%rip), %xmm0
    mulsd %xmm3, %xmm0
    movsd coeff_m2+8(%rip), %xmm1
    movsd %xmm4, %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm7, %xmm0
    movsd coeff_m2+16(%rip), %xmm1
    movsd %xmm5, %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm7, %xmm0
    movsd %xmm0, -96(%rbp)     # M2
    
    # M3 = (11/6)*q_i - (7/6)*q_{i+1} + (1/3)*q_{i+2}
    movsd coeff_m3(%rip), %xmm0
    mulsd %xmm4, %xmm0
    movsd coeff_m3+8(%rip), %xmm1
    movsd %xmm5, %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm7, %xmm0
    movsd coeff_m3+16(%rip), %xmm1
    movsd %xmm6, %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm7, %xmm0
    movsd %xmm0, -104(%rbp)    # M3
    
    # Calculate beta1 = (13/12)*(q_{i-2}-2*q_{i-1}+q_i)^2 + (1/4)*(q_{i-2}-4*q_{i-1}+3*q_i)^2
    movsd %xmm2, %xmm0
    movsd two(%rip), %xmm1
    movsd %xmm3, %xmm7
    mulsd %xmm1, %xmm7
    subsd %xmm7, %xmm0
    addsd %xmm4, %xmm0         # d = q_{i-2} - 2*q_{i-1} + q_i
    
    movsd %xmm0, %xmm7
    mulsd %xmm7, %xmm7         # d^2
    movsd beta_13_12(%rip), %xmm1
    mulsd %xmm1, %xmm7         # (13/12)*d^2
    
    movsd %xmm2, %xmm0
    movsd four(%rip), %xmm1
    movsd %xmm3, %xmm8
    mulsd %xmm1, %xmm8
    subsd %xmm8, %xmm0
    movsd three(%rip), %xmm1
    movsd %xmm4, %xmm8
    mulsd %xmm1, %xmm8
    addsd %xmm8, %xmm0         # d2 = q_{i-2} - 4*q_{i-1} + 3*q_i
    
    movsd %xmm0, %xmm1
    mulsd %xmm1, %xmm1         # d2^2
    movsd beta_1_4(%rip), %xmm8
    mulsd %xmm8, %xmm1         # (1/4)*d2^2
    addsd %xmm1, %xmm7         # beta1
    movsd %xmm7, -112(%rbp)
    
    # Calculate beta2 = (13/12)*(q_{i-1}-2*q_i+q_{i+1})^2 + (1/4)*(q_{i-1}-q_{i+1})^2
    movsd %xmm3, %xmm0
    movsd two(%rip), %xmm1
    movsd %xmm4, %xmm7
    mulsd %xmm1, %xmm7
    subsd %xmm7, %xmm0
    addsd %xmm5, %xmm0         # d
    
    movsd %xmm0, %xmm7
    mulsd %xmm7, %xmm7
    movsd beta_13_12(%rip), %xmm1
    mulsd %xmm1, %xmm7
    
    movsd %xmm3, %xmm0
    subsd %xmm5, %xmm0         # d2 = q_{i-1} - q_{i+1}
    movsd %xmm0, %xmm1
    mulsd %xmm1, %xmm1
    movsd beta_1_4(%rip), %xmm8
    mulsd %xmm8, %xmm1
    addsd %xmm1, %xmm7         # beta2
    movsd %xmm7, -120(%rbp)
    
    # Calculate beta3 = (13/12)*(q_i-2*q_{i+1}+q_{i+2})^2 + (1/4)*(3*q_i-4*q_{i+1}+q_{i+2})^2
    movsd %xmm4, %xmm0
    movsd two(%rip), %xmm1
    movsd %xmm5, %xmm7
    mulsd %xmm1, %xmm7
    subsd %xmm7, %xmm0
    addsd %xmm6, %xmm0         # d
    
    movsd %xmm0, %xmm7
    mulsd %xmm7, %xmm7
    movsd beta_13_12(%rip), %xmm1
    mulsd %xmm1, %xmm7
    
    movsd three(%rip), %xmm0
    movsd %xmm4, %xmm1
    mulsd %xmm0, %xmm1
    movsd four(%rip), %xmm0
    movsd %xmm5, %xmm8
    mulsd %xmm0, %xmm8
    subsd %xmm8, %xmm1
    addsd %xmm6, %xmm1         # d2
    
    movsd %xmm1, %xmm8
    mulsd %xmm8, %xmm8
    movsd beta_1_4(%rip), %xmm0
    mulsd %xmm0, %xmm8
    addsd %xmm8, %xmm7         # beta3
    movsd %xmm7, -128(%rbp)
    
    # Calculate tau5 = |beta1 - beta3|
    movsd -112(%rbp), %xmm0
    movsd -128(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, %xmm1
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm1
    jae .tau5_pos
    movsd neg_one(%rip), %xmm2
    mulsd %xmm2, %xmm0
.tau5_pos:
    movsd %xmm0, -136(%rbp)    # tau5
    
    # Calculate weights for right face (+)
    movsd eps_val(%rip), %xmm7
    
    # alpha_1^+ = gamma_1^+ * (1 + tau5 / (beta1 + eps))
    movsd -112(%rbp), %xmm0
    addsd %xmm7, %xmm0
    movsd -136(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd one(%rip), %xmm0
    addsd %xmm1, %xmm0
    movsd gamma_p(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -144(%rbp)
    
    # alpha_2^+
    movsd -120(%rbp), %xmm0
    addsd %xmm7, %xmm0
    movsd -136(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd one(%rip), %xmm0
    addsd %xmm1, %xmm0
    movsd gamma_p+8(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -152(%rbp)
    
    # alpha_3^+
    movsd -128(%rbp), %xmm0
    addsd %xmm7, %xmm0
    movsd -136(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd one(%rip), %xmm0
    addsd %xmm1, %xmm0
    movsd gamma_p+16(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -160(%rbp)
    
    # Sum alpha^+
    movsd -144(%rbp), %xmm0
    addsd -152(%rbp), %xmm0
    addsd -160(%rbp), %xmm0
    movsd %xmm0, -168(%rbp)
    
    # omega_k^+
    movsd -144(%rbp), %xmm0
    divsd -168(%rbp), %xmm0
    movsd %xmm0, -176(%rbp)
    
    movsd -152(%rbp), %xmm0
    divsd -168(%rbp), %xmm0
    movsd %xmm0, -184(%rbp)
    
    movsd -160(%rbp), %xmm0
    divsd -168(%rbp), %xmm0
    movsd %xmm0, -192(%rbp)
    
    # u+ = omega_1^+ * P1 + omega_2^+ * P2 + omega_3^+ * P3
    movsd -176(%rbp), %xmm0
    mulsd -64(%rbp), %xmm0
    movsd -184(%rbp), %xmm1
    mulsd -72(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -192(%rbp), %xmm1
    mulsd -80(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -200(%rbp)
    
    # Calculate weights for left face (-)
    # alpha_1^-
    movsd -112(%rbp), %xmm0
    addsd %xmm7, %xmm0
    movsd -136(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd one(%rip), %xmm0
    addsd %xmm1, %xmm0
    movsd gamma_m(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -208(%rbp)
    
    # alpha_2^-
    movsd -120(%rbp), %xmm0
    addsd %xmm7, %xmm0
    movsd -136(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd one(%rip), %xmm0
    addsd %xmm1, %xmm0
    movsd gamma_m+8(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -216(%rbp)
    
    # alpha_3^-
    movsd -128(%rbp), %xmm0
    addsd %xmm7, %xmm0
    movsd -136(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd one(%rip), %xmm0
    addsd %xmm1, %xmm0
    movsd gamma_m+16(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -224(%rbp)
    
    # Sum alpha^-
    movsd -208(%rbp), %xmm0
    addsd -216(%rbp), %xmm0
    addsd -224(%rbp), %xmm0
    movsd %xmm0, -232(%rbp)
    
    # omega_k^-
    movsd -208(%rbp), %xmm0
    divsd -232(%rbp), %xmm0
    movsd %xmm0, -240(%rbp)
    
    movsd -216(%rbp), %xmm0
    divsd -232(%rbp), %xmm0
    movsd %xmm0, -248(%rbp)
    
    movsd -224(%rbp), %xmm0
    divsd -232(%rbp), %xmm0
    movsd %xmm0, %xmm1
    
    # u- = omega_1^- * M1 + omega_2^- * M2 + omega_3^- * M3
    movsd -240(%rbp), %xmm0
    mulsd -88(%rbp), %xmm0
    movsd -248(%rbp), %xmm2
    mulsd -96(%rbp), %xmm2
    addsd %xmm2, %xmm0
    mulsd -104(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -200(%rbp)    # Store u- at same location, will move u+
    
    mov %rax, %rsi
    imul $7, %rsi
    add %rcx, %rsi
    mov -24(%rbp), %rdx        # flat pointer
    
    # Get flattening coefficient
    movsd (%rdx,%rax,8), %xmm0 # flat[i]
    
    # Get u+, u-, q_i from temporaries
    movsd -200(%rbp), %xmm1    # u- (computed just now)
    
    # Recalculate u+ carefully to avoid overwrite
    movsd -176(%rbp), %xmm2
    mulsd -64(%rbp), %xmm2
    movsd -184(%rbp), %xmm3
    mulsd -72(%rbp), %xmm3
    addsd %xmm3, %xmm2
    movsd -192(%rbp), %xmm3
    mulsd -80(%rbp), %xmm3
    addsd %xmm3, %xmm2        # xmm2 = u+
    
    movsd %xmm4, %xmm3         # xmm3 = q_i (loaded earlier)
    
    # Compute (u+ - q_i) * (q_i - u-)
    movsd %xmm2, %xmm4
    subsd %xmm3, %xmm4         # u+ - q_i
    movsd %xmm3, %xmm5
    subsd %xmm1, %xmm5         # q_i - u-
    mulsd %xmm5, %xmm4         # product
    
    xorpd %xmm5, %xmm5
    comisd %xmm5, %xmm4
    ja .no_clamp
    
    # Clamp: u+ = u- = q_i
    movsd %xmm3, %xmm2
    movsd %xmm3, %xmm1
    
.no_clamp:
    # Apply flatness
    # u+ = flat[i] * u+ + (1 - flat[i]) * q_i
    movsd %xmm2, %xmm4
    subsd %xmm3, %xmm4
    mulsd %xmm0, %xmm4
    addsd %xmm3, %xmm4
    
    # u- = flat[i] * u- + (1 - flat[i]) * q_i
    movsd %xmm1, %xmm5
    subsd %xmm3, %xmm5
    mulsd %xmm0, %xmm5
    addsd %xmm3, %xmm5
    
    # Store qp and qm
    mov %rax, %rdx
    imul $7, %rdx
    add %rcx, %rdx
    shl $3, %rdx
    
    mov -56(%rbp), %rsi        # qp pointer
    movsd %xmm4, (%rsi,%rdx)   # qp[7*i+v]
    
    mov -48(%rbp), %rsi        # qm pointer
    movsd %xmm5, (%rsi,%rdx)   # qm[7*i+v]
    
    add $1, %rcx
    jmp .var_loop
    
.var_loop_end:
    add $1, %rax
    jmp .cell_loop
    
.cell_loop_end:
    # Apply density and pressure clamps
    xor %rax, %rax
    
.clamp_loop:
    cmp -8(%rbp), %rax
    jge .clamp_done
    
    # Clamp density (variable 0)
    mov %rax, %rdx
    imul $7, %rdx
    shl $3, %rdx
    
    mov -56(%rbp), %rsi
    movsd (%rsi,%rdx), %xmm0
    movsd -32(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%rsi,%rdx)
    
    mov -48(%rbp), %rsi
    movsd (%rsi,%rdx), %xmm0
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%rsi,%rdx)
    
    # Clamp pressure (variable 4)
    mov %rax, %rdx
    imul $7, %rdx
    add $4, %rdx
    shl $3, %rdx
    
    mov -56(%rbp), %rsi
    movsd (%rsi,%rdx), %xmm0
    movsd -40(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%rsi,%rdx)
    
    mov -48(%rbp), %rsi
    movsd (%rsi,%rdx), %xmm0
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%rsi,%rdx)
    
    add $1, %rax
    jmp .clamp_loop
    
.clamp_done:
    add $256, %rsp
    pop %rbp
    ret
