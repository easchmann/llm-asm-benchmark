.section .rodata
.align 8
eps_val: .double 1e-36
one: .double 1.0
two: .double 2.0
three: .double 3.0
four: .double 4.0
five: .double 5.0
six: .double 6.0
seven: .double 7.0
eleven: .double 11.0
thirteen: .double 13.0

beta_13_12: .double 13.0/12.0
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
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    sub $320, %rsp
    
    # rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres, rcx = qm, r8 = qp
    mov %rdi, %r12             # r12 = n
    mov %rsi, %r13             # r13 = q
    mov %rdx, %r14             # r14 = flat
    movsd %xmm0, -8(%rbp)      # smalldens
    movsd %xmm1, -16(%rbp)     # smallpres
    mov %rcx, %r15             # r15 = qm
    mov %r8, %rbx              # rbx = qp
    
    xor %r10, %r10             # i = 0
    
.cell_loop:
    cmp %r12, %r10
    jge .cell_loop_end
    
    xor %r11, %r11             # v = 0
    
.var_loop:
    cmp $7, %r11
    jge .var_loop_end
    
    # Calculate offset in q for cell (i+2), variable v
    # q[7*(i+2)+v] = q + 8*(7*(i+2)+v) = q + 56*(i+2) + 8*v
    mov %r10, %rax
    add $2, %rax
    imul $56, %rax
    add %r11, %rax
    shl $3, %rax               # offset = 8 * (56*(i+2)/8 + v) = 8 * index
    
    # Load 5 stencil points: q_{i-2}, q_{i-1}, q_i, q_{i+1}, q_{i+2}
    movsd -112(%r13,%rax), %xmm2   # q_{i-2}
    movsd -56(%r13,%rax), %xmm3    # q_{i-1}
    movsd (%r13,%rax), %xmm4       # q_i
    movsd 56(%r13,%rax), %xmm5     # q_{i+1}
    movsd 112(%r13,%rax), %xmm6    # q_{i+2}
    
    # Calculate P1 = (1/3)*q_{i-2} - (7/6)*q_{i-1} + (11/6)*q_i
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
    movsd %xmm0, -24(%rbp)     # P1
    
    # Calculate P2 = -(1/6)*q_{i-1} + (5/6)*q_i + (1/3)*q_{i+1}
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
    movsd %xmm0, -32(%rbp)     # P2
    
    # Calculate P3 = (1/3)*q_i + (5/6)*q_{i+1} - (1/6)*q_{i+2}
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
    movsd %xmm0, -40(%rbp)     # P3
    
    # Calculate M1 = -(1/6)*q_{i-2} + (5/6)*q_{i-1} + (1/3)*q_i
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
    movsd %xmm0, -48(%rbp)     # M1
    
    # Calculate M2 = (1/3)*q_{i-1} + (5/6)*q_i - (1/6)*q_{i+1}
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
    movsd %xmm0, -56(%rbp)     # M2
    
    # Calculate M3 = (11/6)*q_i - (7/6)*q_{i+1} + (1/3)*q_{i+2}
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
    movsd %xmm0, -64(%rbp)     # M3
    
    # Calculate beta1 = (13/12)*(q_{i-2}-2*q_{i-1}+q_i)^2 + (1/4)*(q_{i-2}-4*q_{i-1}+3*q_i)^2
    movsd %xmm2, %xmm0
    movsd two(%rip), %xmm1
    movsd %xmm3, %xmm7
    mulsd %xmm1, %xmm7
    subsd %xmm7, %xmm0
    addsd %xmm4, %xmm0
    
    movsd %xmm0, %xmm7
    mulsd %xmm7, %xmm7
    movsd beta_13_12(%rip), %xmm1
    mulsd %xmm1, %xmm7
    
    movsd %xmm2, %xmm0
    movsd four(%rip), %xmm1
    movsd %xmm3, %xmm8
    mulsd %xmm1, %xmm8
    subsd %xmm8, %xmm0
    movsd three(%rip), %xmm1
    movsd %xmm4, %xmm8
    mulsd %xmm1, %xmm8
    addsd %xmm8, %xmm0
    
    movsd %xmm0, %xmm1
    mulsd %xmm1, %xmm1
    movsd beta_1_4(%rip), %xmm8
    mulsd %xmm8, %xmm1
    addsd %xmm1, %xmm7
    movsd %xmm7, -72(%rbp)     # beta1
    
    # Calculate beta2 = (13/12)*(q_{i-1}-2*q_i+q_{i+1})^2 + (1/4)*(q_{i-1}-q_{i+1})^2
    movsd %xmm3, %xmm0
    movsd two(%rip), %xmm1
    movsd %xmm4, %xmm7
    mulsd %xmm1, %xmm7
    subsd %xmm7, %xmm0
    addsd %xmm5, %xmm0
    
    movsd %xmm0, %xmm7
    mulsd %xmm7, %xmm7
    movsd beta_13_12(%rip), %xmm1
    mulsd %xmm1, %xmm7
    
    movsd %xmm3, %xmm0
    subsd %xmm5, %xmm0
    movsd %xmm0, %xmm1
    mulsd %xmm1, %xmm1
    movsd beta_1_4(%rip), %xmm8
    mulsd %xmm8, %xmm1
    addsd %xmm1, %xmm7
    movsd %xmm7, -80(%rbp)     # beta2
    
    # Calculate beta3 = (13/12)*(q_i-2*q_{i+1}+q_{i+2})^2 + (1/4)*(3*q_i-4*q_{i+1}+q_{i+2})^2
    movsd %xmm4, %xmm0
    movsd two(%rip), %xmm1
    movsd %xmm5, %xmm7
    mulsd %xmm1, %xmm7
    subsd %xmm7, %xmm0
    addsd %xmm6, %xmm0
    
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
    addsd %xmm6, %xmm1
    
    movsd %xmm1, %xmm8
    mulsd %xmm8, %xmm8
    movsd beta_1_4(%rip), %xmm0
    mulsd %xmm0, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, -88(%rbp)     # beta3
    
    # Calculate tau5 = |beta1 - beta3|
    movsd -72(%rbp), %xmm0
    movsd -88(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movapd %xmm0, %xmm1
    psrld $31, %xmm1           # Extract sign bit
    cvtdq2pd %xmm1, %xmm1
    orpd %xmm1, %xmm0          # Make absolute value
    
    # Simpler absolute value
    movsd %xmm0, %xmm1
    xorpd %xmm2, %xmm2
    cmpltsd %xmm2, %xmm1
    movsd neg_one(%rip), %xmm2
    andpd %xmm1, %xmm2
    orpd %xmm0, %xmm2
    movapd %xmm2, %xmm0
    
    movsd %xmm0, -96(%rbp)     # tau5
    
    # Calculate weights
    movsd eps_val(%rip), %xmm7
    
    # alpha^+ weights
    movsd -72(%rbp), %xmm0
    addsd %xmm7, %xmm0
    movsd -96(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd one(%rip), %xmm1
    movsd gamma_p(%rip), %xmm0
    mulsd %xmm0, %xmm1
    movsd %xmm1, -104(%rbp)    # alpha_1^+
    
    movsd -80(%rbp), %xmm0
    addsd %xmm7, %xmm0
    movsd -96(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd one(%rip), %xmm1
    movsd gamma_p+8(%rip), %xmm0
    mulsd %xmm0, %xmm1
    movsd %xmm1, -112(%rbp)    # alpha_2^+
    
    movsd -88(%rbp), %xmm0
    addsd %xmm7, %xmm0
    movsd -96(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd one(%rip), %xmm1
    movsd gamma_p+16(%rip), %xmm0
    mulsd %xmm0, %xmm1
    movsd %xmm1, -120(%rbp)    # alpha_3^+
    
    # Sum alpha^+
    movsd -104(%rbp), %xmm0
    addsd -112(%rbp), %xmm0
    addsd -120(%rbp), %xmm0
    movsd %xmm0, -128(%rbp)
    
    # Calculate u+ = sum(omega_k^+ * P_k)
    movsd -104(%rbp), %xmm0
    divsd -128(%rbp), %xmm0
    mulsd -24(%rbp), %xmm0     # omega_1^+ * P1
    
    movsd -112(%rbp), %xmm1
    divsd -128(%rbp), %xmm1
    mulsd -32(%rbp), %xmm1     # omega_2^+ * P2
    addsd %xmm1, %xmm0
    
    movsd -120(%rbp), %xmm1
    divsd -128(%rbp), %xmm1
    mulsd -40(%rbp), %xmm1     # omega_3^+ * P3
    addsd %xmm1, %xmm0
    movsd %xmm0, -136(%rbp)    # u+
    
    # alpha^- weights
    movsd -72(%rbp), %xmm0
    addsd %xmm7, %xmm0
    movsd -96(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd one(%rip), %xmm1
    movsd gamma_m(%rip), %xmm0
    mulsd %xmm0, %xmm1
    movsd %xmm1, -144(%rbp)    # alpha_1^-
    
    movsd -80(%rbp), %xmm0
    addsd %xmm7, %xmm0
    movsd -96(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd one(%rip), %xmm1
    movsd gamma_m+8(%rip), %xmm0
    mulsd %xmm0, %xmm1
    movsd %xmm1, -152(%rbp)    # alpha_2^-
    
    movsd -88(%rbp), %xmm0
    addsd %xmm7, %xmm0
    movsd -96(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd one(%rip), %xmm1
    movsd gamma_m+16(%rip), %xmm0
    mulsd %xmm0, %xmm1
    movsd %xmm1, -160(%rbp)    # alpha_3^-
    
    # Sum alpha^-
    movsd -144(%rbp), %xmm0
    addsd -152(%rbp), %xmm0
    addsd -160(%rbp), %xmm0
    movsd %xmm0, -168(%rbp)
    
    # Calculate u- = sum(omega_k^- * M_k)
    movsd -144(%rbp), %xmm0
    divsd -168(%rbp), %xmm0
    mulsd -48(%rbp), %xmm0     # omega_1^- * M1
    
    movsd -152(%rbp), %xmm1
    divsd -168(%rbp), %xmm1
    mulsd -56(%rbp), %xmm1     # omega_2^- * M2
    addsd %xmm1, %xmm0
    
    movsd -160(%rbp), %xmm1
    divsd -168(%rbp), %xmm1
    mulsd -64(%rbp), %xmm1     # omega_3^- * M3
    addsd %xmm1, %xmm0
    movsd %xmm0, -176(%rbp)    # u-
    
    # Check if (u+ - q_i) * (q_i - u-) <= 0
    movsd -136(%rbp), %xmm0    # u+
    subsd %xmm4, %xmm0         # u+ - q_i
    
    movsd %xmm4, %xmm1         # q_i
    movsd -176(%rbp), %xmm2    # u-
    subsd %xmm2, %xmm1         # q_i - u-
    
    mulsd %xmm1, %xmm0         # product
    
    xorpd %xmm1, %xmm1
    cmpltsd %xmm1, %xmm0
    orpd %xmm0, %xmm1          # NaN or negative -> clamp
    
    movsd -136(%rbp), %xmm0    # u+
    movsd %xmm4, %xmm2         # q_i
    movsd %xmm0, %xmm3
    subsd %xmm2, %xmm3
    comisd %xmm1, %xmm1        # test if NaN
    jp .clamp_val
    cmpltsd one(%rip), %xmm1   # test sign
    jne .no_clamp_val
    
.clamp_val:
    movsd %xmm2, %xmm0         # u+ = q_i
    movsd %xmm2, -136(%rbp)
    movsd %xmm2, -176(%rbp)    # u- = q_i
    
.no_clamp_val:
    # Apply flatness coefficient
    movsd (%r14,%r10,8), %xmm0 # flat[i]
    
    # u+ = flat[i] * u+ + (1 - flat[i]) * q_i
    movsd -136(%rbp), %xmm1
    movsd %xmm4, %xmm2
    subsd %xmm2, %xmm1         # u+ - q_i
    mulsd %xmm0, %xmm1         # flat * (u+ - q_i)
    addsd %xmm2, %xmm1         # + q_i
    movsd %xmm1, -184(%rbp)    # final u+
    
    # u- = flat[i] * u- + (1 - flat[i]) * q_i
    movsd -176(%rbp), %xmm1
    movsd %xmm4, %xmm2
    subsd %xmm2, %xmm1         # u- - q_i
    mulsd %xmm0, %xmm1         # flat * (u- - q_i)
    addsd %xmm2, %xmm1         # + q_i
    movsd %xmm1, -192(%rbp)    # final u-
    
    # Store in qp and qm
    mov %r10, %rdx
    imul $7, %rdx
    add %r11, %rdx
    shl $3, %rdx
    
    movsd -184(%rbp), %xmm0
    movsd %xmm0, (%rbx,%rdx)   # qp[7*i+v]
    
    movsd -192(%rbp), %xmm0
    movsd %xmm0, (%r15,%rdx)   # qm[7*i+v]
    
    add $1, %r11
    jmp .var_loop
    
.var_loop_end:
    add $1, %r10
    jmp .cell_loop
    
.cell_loop_end:
    # Apply density and pressure clamps
    xor %r10, %r10
    
.clamp_loop:
    cmp %r12, %r10
    jge .clamp_done
    
    # Clamp density (variable 0)
    mov %r10, %rdx
    imul $7, %rdx
    shl $3, %rdx
    
    movsd (%rbx,%rdx), %xmm0   # qp density
    movsd -8(%rbp), %xmm1      # smalldens
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%rbx,%rdx)
    
    movsd (%r15,%rdx), %xmm0   # qm density
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%r15,%rdx)
    
    # Clamp pressure (variable 4)
    mov %r10, %rdx
    imul $7, %rdx
    add $4, %rdx
    shl $3, %rdx
    
    movsd (%rbx,%rdx), %xmm0   # qp pressure
    movsd -16(%rbp), %xmm1     # smallpres
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%rbx,%rdx)
    
    movsd (%r15,%rdx), %xmm0   # qm pressure
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%r15,%rdx)
    
    add $1, %r10
    jmp .clamp_loop
    
.clamp_done:
    add $320, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
neg_one: .double -1.0
