.section .rodata
.align 8
const_1_3:      .double 0.33333333333333333
const_neg_1_6:  .double -0.16666666666667
const_5_6:      .double 0.83333333333333
const_neg_7_6:  .double -1.16666666666667
const_11_6:     .double 1.83333333333333
const_13_12:    .double 1.08333333333333
const_1_4:      .double 0.25
const_eps:      .double 1e-36
const_0_1:      .double 0.1
const_0_3:      .double 0.3
const_0_6:      .double 0.6
const_1:        .double 1.0
const_2:        .double 2.0
const_3:        .double 3.0
const_4:        .double 4.0
const_0:        .double 0.0

.text
.globl spark_weno

spark_weno:
    pushq %rbp
    movq %rsp, %rbp
    subq $320, %rsp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Arguments: %rdi=n, %rsi=q, %rdx=flat, %xmm0=smalldens, %xmm1=smallpres, %rcx=qm, %r8=qp
    movq %rdi, %r12          # n
    movq %rsi, %r13          # q
    movq %rdx, %r14          # flat
    movq %rcx, %r15          # qm
    movq %r8, %rbx           # qp
    movsd %xmm0, -8(%rbp)    # smalldens
    movsd %xmm1, -16(%rbp)   # smallpres
    
    xorq %r10, %r10          # i = 0 (cell counter)
    
.loop_cells:
    cmpq %r12, %r10
    jge .end_cells
    
    # For each of 7 variables
    xorq %r11, %r11          # v = 0
    
.loop_vars:
    cmpq $7, %r11
    jge .end_vars
    
    # Calculate indices for q array
    # q is indexed as q[7*(i+2)+v] for cell i
    # Cell i is at absolute index i+2 in the ghost cell numbering
    movq %r10, %rax
    addq $2, %rax            # absolute index = i+2
    
    # q_{i-2} is at absolute index i+2-4 = i-2
    movq %rax, %rcx
    subq $4, %rcx            # i-2
    imulq $7, %rcx
    addq %r11, %rcx          # index for q_{i-2}
    movsd (%r13,%rcx,8), %xmm0
    
    # q_{i-1} is at absolute index i+2-2 = i
    movq %rax, %rcx
    subq $2, %rcx            # i
    imulq $7, %rcx
    addq %r11, %rcx
    movsd (%r13,%rcx,8), %xmm1
    
    # q_i is at absolute index i+2
    movq %rax, %rcx
    imulq $7, %rcx
    addq %r11, %rcx
    movsd (%r13,%rcx,8), %xmm2
    
    # q_{i+1} is at absolute index i+2+2 = i+4
    movq %rax, %rcx
    addq $2, %rcx            # i+4
    imulq $7, %rcx
    addq %r11, %rcx
    movsd (%r13,%rcx,8), %xmm3
    
    # q_{i+2} is at absolute index i+2+4 = i+6
    movq %rax, %rcx
    addq $4, %rcx            # i+6
    imulq $7, %rcx
    addq %r11, %rcx
    movsd (%r13,%rcx,8), %xmm4
    
    # Compute P1, P2, P3 (candidates for right face)
    # P1 = (1/3) q_{i-2} - (7/6) q_{i-1} + (11/6) q_i
    movsd %xmm0, %xmm5
    mulsd const_1_3(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd const_neg_7_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd const_11_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 0(%rsp)     # P1
    
    # P2 = -(1/6) q_{i-1} + (5/6) q_i + (1/3) q_{i+1}
    movsd %xmm1, %xmm5
    mulsd const_neg_1_6(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd const_5_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd const_1_3(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 8(%rsp)     # P2
    
    # P3 = (1/3) q_i + (5/6) q_{i+1} - (1/6) q_{i+2}
    movsd %xmm2, %xmm5
    mulsd const_1_3(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd const_5_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd const_neg_1_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 16(%rsp)    # P3
    
    # Compute smoothness indicators
    # beta1 = 13/12 (q_{i-2} - 2 q_{i-1} + q_i)^2 + 1/4 (q_{i-2} - 4 q_{i-1} + 3 q_i)^2
    movsd %xmm0, %xmm5
    movsd const_2(%rip), %xmm6
    mulsd %xmm1, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5      # (q_{i-2} - 2q_{i-1} + q_i)^2
    movsd const_13_12(%rip), %xmm6
    mulsd %xmm5, %xmm6
    
    movsd %xmm0, %xmm5
    movsd const_4(%rip), %xmm7
    mulsd %xmm1, %xmm7
    subsd %xmm7, %xmm5
    movsd const_3(%rip), %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm5
    mulsd %xmm5, %xmm5      # (q_{i-2} - 4q_{i-1} + 3q_i)^2
    movsd const_1_4(%rip), %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, 24(%rsp)    # beta1
    
    # beta2 = 13/12 (q_{i-1} - 2 q_i + q_{i+1})^2 + 1/4 (q_{i-1} - q_{i+1})^2
    movsd %xmm1, %xmm5
    movsd const_2(%rip), %xmm6
    mulsd %xmm2, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5
    movsd const_13_12(%rip), %xmm6
    mulsd %xmm5, %xmm6
    
    movsd %xmm1, %xmm5
    subsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5
    movsd const_1_4(%rip), %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, 32(%rsp)    # beta2
    
    # beta3 = 13/12 (q_i - 2 q_{i+1} + q_{i+2})^2 + 1/4 (3 q_i - 4 q_{i+1} + q_{i+2})^2
    movsd %xmm2, %xmm5
    movsd const_2(%rip), %xmm6
    mulsd %xmm3, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5
    movsd const_13_12(%rip), %xmm6
    mulsd %xmm5, %xmm6
    
    movsd const_3(%rip), %xmm5
    mulsd %xmm2, %xmm5
    movsd const_4(%rip), %xmm7
    mulsd %xmm3, %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5
    movsd const_1_4(%rip), %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, 40(%rsp)    # beta3
    
    # tau5 = |beta1 - beta3|
    movsd 24(%rsp), %xmm5
    movsd 40(%rsp), %xmm6
    subsd %xmm6, %xmm5
    movq $0x7fffffffffffffff, %rax
    movq %rax, -24(%rbp)
    andpd -24(%rbp), %xmm5
    movsd %xmm5, 48(%rsp)    # tau5
    
    # Compute M1, M2, M3
    # M1 = -(1/6) q_{i-2} + (5/6) q_{i-1} + (1/3) q_i
    movsd %xmm0, %xmm5
    mulsd const_neg_1_6(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd const_5_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd const_1_3(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 56(%rsp)    # M1
    
    # M2 = (1/3) q_{i-1} + (5/6) q_i - (1/6) q_{i+1}
    movsd %xmm1, %xmm5
    mulsd const_1_3(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd const_5_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd const_neg_1_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 64(%rsp)    # M2
    
    # M3 = (11/6) q_i - (7/6) q_{i+1} + (1/3) q_{i+2}
    movsd %xmm2, %xmm5
    mulsd const_11_6(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd const_neg_7_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd const_1_3(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 72(%rsp)    # M3
    
    # Compute weights for right face
    movsd const_eps(%rip), %xmm7
    movsd 48(%rsp), %xmm8
    
    # alpha_1+ = gamma_1+ * (1 + tau5 / (beta_1 + eps))
    movsd 24(%rsp), %xmm5
    addsd %xmm7, %xmm5
    movsd %xmm8, %xmm6
    addsd %xmm5, %xmm6
    divsd %xmm5, %xmm6
    movsd const_0_1(%rip), %xmm5
    mulsd %xmm6, %xmm5
    movsd %xmm5, 80(%rsp)
    
    # alpha_2+ = gamma_2+ * (1 + tau5 / (beta_2 + eps))
    movsd 32(%rsp), %xmm5
    addsd %xmm7, %xmm5
    movsd %xmm8, %xmm6
    addsd %xmm5, %xmm6
    divsd %xmm5, %xmm6
    movsd const_0_6(%rip), %xmm5
    mulsd %xmm6, %xmm5
    movsd %xmm5, 88(%rsp)
    
    # alpha_3+ = gamma_3+ * (1 + tau5 / (beta_3 + eps))
    movsd 40(%rsp), %xmm5
    addsd %xmm7, %xmm5
    movsd %xmm8, %xmm6
    addsd %xmm5, %xmm6
    divsd %xmm5, %xmm6
    movsd const_0_3(%rip), %xmm5
    mulsd %xmm6, %xmm5
    movsd %xmm5, 96(%rsp)
    
    # Normalize: omega_k+ = alpha_k+ / sum(alpha_k+)
    movsd 80(%rsp), %xmm5
    movsd 88(%rsp), %xmm6
    addsd %xmm6, %xmm5
    movsd 96(%rsp), %xmm6
    addsd %xmm6, %xmm5
    
    movsd 80(%rsp), %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, 80(%rsp)
    
    movsd 88(%rsp), %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, 88(%rsp)
    
    movsd 96(%rsp), %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, 96(%rsp)
    
    # Compute weights for left face
    # alpha_1- = gamma_1- * (1 + tau5 / (beta_3 + eps))
    movsd 40(%rsp), %xmm5
    addsd %xmm7, %xmm5
    movsd %xmm8, %xmm6
    addsd %xmm5, %xmm6
    divsd %xmm5, %xmm6
    movsd const_0_3(%rip), %xmm5
    mulsd %xmm6, %xmm5
    movsd %xmm5, 104(%rsp)
    
    # alpha_2- = gamma_2- * (1 + tau5 / (beta_2 + eps))
    movsd 32(%rsp), %xmm5
    addsd %xmm7, %xmm5
    movsd %xmm8, %xmm6
    addsd %xmm5, %xmm6
    divsd %xmm5, %xmm6
    movsd const_0_6(%rip), %xmm5
    mulsd %xmm6, %xmm5
    movsd %xmm5, 112(%rsp)
    
    # alpha_3- = gamma_3- * (1 + tau5 / (beta_1 + eps))
    movsd 24(%rsp), %xmm5
    addsd %xmm7, %xmm5
    movsd %xmm8, %xmm6
    addsd %xmm5, %xmm6
    divsd %xmm5, %xmm6
    movsd const_0_1(%rip), %xmm5
    mulsd %xmm6, %xmm5
    movsd %xmm5, 120(%rsp)
    
    # Normalize: omega_k- = alpha_k- / sum(alpha_k-)
    movsd 104(%rsp), %xmm5
    movsd 112(%rsp), %xmm6
    addsd %xmm6, %xmm5
    movsd 120(%rsp), %xmm6
    addsd %xmm6, %xmm5
    
    movsd 104(%rsp), %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, 104(%rsp)
    
    movsd 112(%rsp), %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, 112(%rsp)
    
    movsd 120(%rsp), %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, 120(%rsp)
    
    # Get flat[i]
    movq %r10, %rax
    imulq $8, %rax
    movsd (%r14,%rax), %xmm9  # f
    
    # u+ = f * (omega_1+ * P1 + omega_2+ * P2 + omega_3+ * P3) + (1-f) * q_i
    movsd 0(%rsp), %xmm5     # P1
    movsd 80(%rsp), %xmm6    # omega_1+
    mulsd %xmm6, %xmm5
    movsd 8(%rsp), %xmm6     # P2
    movsd 88(%rsp), %xmm7    # omega_2+
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd 16(%rsp), %xmm6    # P3
    movsd 96(%rsp), %xmm7    # omega_3+
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    
    mulsd %xmm9, %xmm5       # f * sum
    movsd const_1(%rip), %xmm6
    movsd %xmm9, %xmm7
    subsd %xmm7, %xmm6       # 1 - f
    mulsd %xmm2, %xmm6       # (1-f) * q_i
    addsd %xmm6, %xmm5       # u+
    movsd %xmm5, 128(%rsp)
    
    # u- = f * (omega_1- * M1 + omega_2- * M2 + omega_3- * M3) + (1-f) * q_i
    movsd 56(%rsp), %xmm5    # M1
    movsd 104(%rsp), %xmm6   # omega_1-
    mulsd %xmm6, %xmm5
    movsd 64(%rsp), %xmm6    # M2
    movsd 112(%rsp), %xmm7   # omega_2-
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd 72(%rsp), %xmm6    # M3
    movsd 120(%rsp), %xmm7   # omega_3-
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    
    mulsd %xmm9, %xmm5       # f * sum
    movsd const_1(%rip), %xmm6
    movsd %xmm9, %xmm7
    subsd %xmm7, %xmm6       # 1 - f
    mulsd %xmm2, %xmm6       # (1-f) * q_i
    addsd %xmm6, %xmm5       # u-
    movsd %xmm5, 136(%rsp)
    
    # Check if (u+ - q_i)(q_i - u-) <= 0
    movsd 128(%rsp), %xmm5   # u+
    subsd %xmm2, %xmm5       # u+ - q_i
    
    movsd %xmm2, %xmm6       # q_i
    movsd 136(%rsp), %xmm7   # u-
    subsd %xmm7, %xmm6       # q_i - u-
    
    mulsd %xmm6, %xmm5       # product
    
    movsd const_0(%rip), %xmm6
    comisd %xmm6, %xmm5
    jbe .monotone_fix_var
    jmp .monotone_ok_var
    
.monotone_fix_var:
    movsd %xmm2, 128(%rsp)   # u+ = q_i
    movsd %xmm2, 136(%rsp)   # u- = q_i
    
.monotone_ok_var:
    # Store u+ to qp and u- to qm
    movq %r10, %rax
    imulq $7, %rax
    addq %r11, %rax
    imulq $8, %rax
    
    movsd 128(%rsp), %xmm5   # u+
    movsd %xmm5, (%rbx,%rax)
    
    movsd 136(%rsp), %xmm5   # u-
    movsd %xmm5, (%r15,%rax)
    
    addq $1, %r11
    jmp .loop_vars
    
.end_vars:
    addq $1, %r10
    jmp .loop_cells
    
.end_cells:
    # Apply floor to density and pressure
    xorq %r10, %r10          # i = 0
    
.loop_floor:
    cmpq %r12, %r10
    jge .end_floor
    
    # qp[7*i + 0] <- max(smalldens, qp[7*i + 0])
    movq %r10, %rax
    imulq $56, %rax          # 7*i*8
    movsd (%rbx,%rax), %xmm5
    movsd -8(%rbp), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm5, (%rbx,%rax)
    
    # qp[7*i + 4] <- max(smallpres, qp[7*i + 4])
    movq %r10, %rax
    imulq $56, %rax
    addq $32, %rax           # +4*8
    movsd (%rbx,%rax), %xmm5
    movsd -16(%rbp), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm5, (%rbx,%rax)
    
    # qm[7*i + 0] <- max(smalldens, qm[7*i + 0])
    movq %r10, %rax
    imulq $56, %rax
    movsd (%r15,%rax), %xmm5
    movsd -8(%rbp), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm5, (%r15,%rax)
    
    # qm[7*i + 4] <- max(smallpres, qm[7*i + 4])
    movq %r10, %rax
    imulq $56, %rax
    addq $32, %rax           # +4*8
    movsd (%r15,%rax), %xmm5
    movsd -16(%rbp), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm5, (%r15,%rax)
    
    addq $1, %r10
    jmp .loop_floor
    
.end_floor:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    addq $320, %rsp
    popq %rbp
    ret
