.globl spark_weno
spark_weno:
    # System V x86-64 ABI: rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres
    # rcx=qm, r8=qp
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    subq $256, %rsp
    
    mov %rdi, %r12          # r12 = n
    mov %rsi, %r13          # r13 = q
    mov %rdx, %r14          # r14 = flat
    mov %rcx, %r15          # r15 = qm
    mov %r8, %rbx           # rbx = qp
    
    movsd %xmm0, 0(%rsp)    # smalldens at [rsp]
    movsd %xmm1, 8(%rsp)    # smallpres at [rsp+8]
    
    xor %r9d, %r9d          # i = 0
    
.Lcell_loop:
    cmp %r9d, %r12d
    jge .Lend_cells
    
    # Load flat[i]
    mov %r9, %rax
    movsd (%r14, %rax, 8), %xmm15
    
    xor %r10d, %r10d        # v = 0
    
.Lvar_loop:
    cmp $7, %r10d
    jge .Lend_vars
    
    # Compute byte offset into q: 56*i + 8*v
    mov %r9, %rax
    imul $7, %rax
    add %r10, %rax
    imul $8, %rax
    
    # Load q_{i-2}, q_{i-1}, q_i, q_{i+1}, q_{i+2}
    movsd (%r13, %rax), %xmm0       # q_{i-2}
    movsd 56(%r13, %rax), %xmm1     # q_{i-1}
    movsd 112(%r13, %rax), %xmm2    # q_i
    movsd 168(%r13, %rax), %xmm3    # q_{i+1}
    movsd 224(%r13, %rax), %xmm4    # q_{i+2}
    
    # Compute P1 = (1/3)*q_{i-2} - (7/6)*q_{i-1} + (11/6)*q_i
    movsd %xmm0, %xmm5
    mulsd .LC0(%rip), %xmm5         # xmm5 = (1/3)*q_{i-2}
    movsd %xmm1, %xmm6
    mulsd .LC1(%rip), %xmm6         # xmm6 = (7/6)*q_{i-1}
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd .LC2(%rip), %xmm6         # xmm6 = (11/6)*q_i
    addsd %xmm6, %xmm5
    movsd %xmm5, 16(%rsp)           # P1
    
    # Compute P2 = -(1/6)*q_{i-1} + (5/6)*q_i + (1/3)*q_{i+1}
    movsd %xmm1, %xmm5
    mulsd .LC3_neg(%rip), %xmm5     # xmm5 = -(1/6)*q_{i-1}
    movsd %xmm2, %xmm6
    mulsd .LC4(%rip), %xmm6         # xmm6 = (5/6)*q_i
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd .LC0(%rip), %xmm6         # xmm6 = (1/3)*q_{i+1}
    addsd %xmm6, %xmm5
    movsd %xmm5, 24(%rsp)           # P2
    
    # Compute P3 = (1/3)*q_i + (5/6)*q_{i+1} - (1/6)*q_{i+2}
    movsd %xmm2, %xmm5
    mulsd .LC0(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd .LC4(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd .LC3(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm5, 32(%rsp)           # P3
    
    # Compute M1 = -(1/6)*q_{i-2} + (5/6)*q_{i-1} + (1/3)*q_i
    movsd %xmm0, %xmm5
    mulsd .LC3_neg(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd .LC4(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd .LC0(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 40(%rsp)           # M1
    
    # Compute M2 = (1/3)*q_{i-1} + (5/6)*q_i - (1/6)*q_{i+1}
    movsd %xmm1, %xmm5
    mulsd .LC0(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd .LC4(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd .LC3(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm5, 48(%rsp)           # M2
    
    # Compute M3 = (11/6)*q_i - (7/6)*q_{i+1} + (1/3)*q_{i+2}
    movsd %xmm2, %xmm5
    mulsd .LC2(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd .LC1(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd .LC0(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 56(%rsp)           # M3
    
    # Compute smoothness indicators
    # beta1 = (13/12)*(q_{i-2} - 2*q_{i-1} + q_i)^2 + (1/4)*(q_{i-2} - 4*q_{i-1} + 3*q_i)^2
    movsd %xmm0, %xmm5
    movsd .LC5(%rip), %xmm6
    mulsd %xmm1, %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm5, %xmm6
    subsd %xmm2, %xmm6
    mulsd %xmm6, %xmm6              # (q_{i-2} - 2*q_{i-1} + q_i)^2
    mulsd .LC6(%rip), %xmm6
    movsd %xmm5, %xmm7
    movsd .LC7(%rip), %xmm8
    mulsd %xmm1, %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm7, %xmm8
    subsd %xmm2, %xmm8
    movsd .LC8(%rip), %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm7
    mulsd %xmm7, %xmm7              # (q_{i-2} - 4*q_{i-1} + 3*q_i)^2
    mulsd .LC9(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, 64(%rsp)           # beta1
    
    # beta2 = (13/12)*(q_{i-1} - 2*q_i + q_{i+1})^2 + (1/4)*(q_{i-1} - q_{i+1})^2
    movsd %xmm1, %xmm5
    movsd .LC5(%rip), %xmm6
    mulsd %xmm2, %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm5, %xmm6
    subsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6              # (q_{i-1} - 2*q_i + q_{i+1})^2
    mulsd .LC6(%rip), %xmm6
    movsd %xmm1, %xmm7
    subsd %xmm3, %xmm7
    mulsd %xmm7, %xmm7              # (q_{i-1} - q_{i+1})^2
    mulsd .LC9(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, 72(%rsp)           # beta2
    
    # beta3 = (13/12)*(q_i - 2*q_{i+1} + q_{i+2})^2 + (1/4)*(3*q_i - 4*q_{i+1} + q_{i+2})^2
    movsd %xmm2, %xmm5
    movsd .LC5(%rip), %xmm6
    mulsd %xmm3, %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm5, %xmm6
    subsd %xmm4, %xmm6
    mulsd %xmm6, %xmm6              # (q_i - 2*q_{i+1} + q_{i+2})^2
    mulsd .LC6(%rip), %xmm6
    movsd .LC8(%rip), %xmm7
    mulsd %xmm2, %xmm7
    movsd .LC7(%rip), %xmm8
    mulsd %xmm3, %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm7, %xmm8
    addsd %xmm4, %xmm8
    mulsd %xmm8, %xmm8              # (3*q_i - 4*q_{i+1} + q_{i+2})^2
    mulsd .LC9(%rip), %xmm8
    addsd %xmm8, %xmm6
    movsd %xmm6, 80(%rsp)           # beta3
    
    # tau5 = |beta1 - beta3|
    movsd 64(%rsp), %xmm5
    movsd 80(%rsp), %xmm6
    subsd %xmm6, %xmm5
    andpd .LC_abs_mask(%rip), %xmm5
    movsd %xmm5, 88(%rsp)           # tau5
    
    # Compute weights for right face (P values)
    # eps = 1e-36
    movsd .LC10(%rip), %xmm7
    
    # alpha^+_1 = gamma^+_1 * (1 + tau5 / (beta1 + eps))
    movsd 64(%rsp), %xmm5
    addsd %xmm7, %xmm5
    movsd 88(%rsp), %xmm6
    divsd %xmm5, %xmm6
    addsd .LC11(%rip), %xmm6         # 1 + tau5/(beta1+eps)
    mulsd .LC12(%rip), %xmm6         # gamma^+_1 = 0.1
    movsd %xmm6, 96(%rsp)           # alpha^+_1
    
    # alpha^+_2 = gamma^+_2 * (1 + tau5 / (beta2 + eps))
    movsd 72(%rsp), %xmm5
    addsd %xmm7, %xmm5
    movsd 88(%rsp), %xmm6
    divsd %xmm5, %xmm6
    addsd .LC11(%rip), %xmm6
    mulsd .LC13(%rip), %xmm6         # gamma^+_2 = 0.6
    movsd %xmm6, 104(%rsp)          # alpha^+_2
    
    # alpha^+_3 = gamma^+_3 * (1 + tau5 / (beta3 + eps))
    movsd 80(%rsp), %xmm5
    addsd %xmm7, %xmm5
    movsd 88(%rsp), %xmm6
    divsd %xmm5, %xmm6
    addsd .LC11(%rip), %xmm6
    mulsd .LC14(%rip), %xmm6         # gamma^+_3 = 0.3
    movsd %xmm6, 112(%rsp)          # alpha^+_3
    
    # sum_alpha^+ = alpha^+_1 + alpha^+_2 + alpha^+_3
    movsd 96(%rsp), %xmm5
    addsd 104(%rsp), %xmm5
    addsd 112(%rsp), %xmm5
    movsd %xmm5, 120(%rsp)          # sum_alpha^+
    
    # omega^+_k = alpha^+_k / sum_alpha^+
    movsd 120(%rsp), %xmm8
    movsd 96(%rsp), %xmm5
    divsd %xmm8, %xmm5
    movsd %xmm5, 96(%rsp)           # omega^+_1
    movsd 104(%rsp), %xmm5
    divsd %xmm8, %xmm5
    movsd %xmm5, 104(%rsp)          # omega^+_2
    movsd 112(%rsp), %xmm5
    divsd %xmm8, %xmm5
    movsd %xmm5, 112(%rsp)          # omega^+_3
    
    # Compute weights for left face (M values)
    # alpha^-_1 = gamma^-_1 * (1 + tau5 / (beta1 + eps))
    movsd 64(%rsp), %xmm5
    addsd %xmm7, %xmm5
    movsd 88(%rsp), %xmm6
    divsd %xmm5, %xmm6
    addsd .LC11(%rip), %xmm6
    mulsd .LC15(%rip), %xmm6         # gamma^-_1 = 0.3
    movsd %xmm6, 128(%rsp)          # alpha^-_1
    
    # alpha^-_2 = gamma^-_2 * (1 + tau5 / (beta2 + eps))
    movsd 72(%rsp), %xmm5
    addsd %xmm7, %xmm5
    movsd 88(%rsp), %xmm6
    divsd %xmm5, %xmm6
    addsd .LC11(%rip), %xmm6
    mulsd .LC13(%rip), %xmm6         # gamma^-_2 = 0.6
    movsd %xmm6, 136(%rsp)          # alpha^-_2
    
    # alpha^-_3 = gamma^-_3 * (1 + tau5 / (beta3 + eps))
    movsd 80(%rsp), %xmm5
    addsd %xmm7, %xmm5
    movsd 88(%rsp), %xmm6
    divsd %xmm5, %xmm6
    addsd .LC11(%rip), %xmm6
    mulsd .LC12(%rip), %xmm6         # gamma^-_3 = 0.1
    movsd %xmm6, 144(%rsp)          # alpha^-_3
    
    # sum_alpha^- = alpha^-_1 + alpha^-_2 + alpha^-_3
    movsd 128(%rsp), %xmm5
    addsd 136(%rsp), %xmm5
    addsd 144(%rsp), %xmm5
    movsd %xmm5, 152(%rsp)          # sum_alpha^-
    
    # omega^-_k = alpha^-_k / sum_alpha^-
    movsd 152(%rsp), %xmm8
    movsd 128(%rsp), %xmm5
    divsd %xmm8, %xmm5
    movsd %xmm5, 128(%rsp)          # omega^-_1
    movsd 136(%rsp), %xmm5
    divsd %xmm8, %xmm5
    movsd %xmm5, 136(%rsp)          # omega^-_2
    movsd 144(%rsp), %xmm5
    divsd %xmm8, %xmm5
    movsd %xmm5, 144(%rsp)          # omega^-_3
    
    # u+ = flat[i] * sum_k(omega^+_k * P_k) + (1 - flat[i]) * q_i
    movsd 16(%rsp), %xmm5
    mulsd 96(%rsp), %xmm5
    movsd 24(%rsp), %xmm6
    mulsd 104(%rsp), %xmm6
    addsd %xmm6, %xmm5
    movsd 32(%rsp), %xmm6
    mulsd 112(%rsp), %xmm6
    addsd %xmm6, %xmm5              # sum_k(omega^+_k * P_k)
    
    movsd %xmm15, %xmm6             # flat[i]
    mulsd %xmm5, %xmm6
    movsd .LC11(%rip), %xmm7
    subsd %xmm15, %xmm7             # 1 - flat[i]
    movsd 112(%r13,%rax), %xmm8     # q_i
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm6
    movsd %xmm6, 160(%rsp)          # u+
    
    # u- = flat[i] * sum_k(omega^-_k * M_k) + (1 - flat[i]) * q_i
    movsd 40(%rsp), %xmm5
    mulsd 128(%rsp), %xmm5
    movsd 48(%rsp), %xmm6
    mulsd 136(%rsp), %xmm6
    addsd %xmm6, %xmm5
    movsd 56(%rsp), %xmm6
    mulsd 144(%rsp), %xmm6
    addsd %xmm6, %xmm5              # sum_k(omega^-_k * M_k)
    
    movsd %xmm15, %xmm6
    mulsd %xmm5, %xmm6
    movsd .LC11(%rip), %xmm7
    subsd %xmm15, %xmm7
    movsd 112(%r13,%rax), %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm6
    movsd %xmm6, 168(%rsp)          # u-
    
    # Monotonicity check: if (u+ - q_i)*(q_i - u-) <= 0: u+ = u- = q_i
    movsd 160(%rsp), %xmm5
    movsd 112(%r13,%rax), %xmm6
    subsd %xmm6, %xmm5              # u+ - q_i
    
    movsd %xmm6, %xmm7
    movsd 168(%rsp), %xmm8
    subsd %xmm8, %xmm7              # q_i - u-
    
    mulsd %xmm7, %xmm5              # (u+ - q_i)*(q_i - u-)
    
    xorpd %xmm7, %xmm7              # xmm7 = 0.0
    ucomisd %xmm7, %xmm5            # Compare xmm5 with 0.0
    jbe .Lmonotonicity_check        # if (product) <= 0, jump
    jmp .Lno_monotonicity_fix
    
.Lmonotonicity_check:
    movsd 112(%r13,%rax), %xmm5
    movsd %xmm5, 160(%rsp)
    movsd %xmm5, 168(%rsp)
    
.Lno_monotonicity_fix:
    # Store results
    # qp[7*i + v] = u+
    # qm[7*i + v] = u-
    mov %r9, %rcx
    imul $7, %rcx
    add %r10, %rcx
    imul $8, %rcx
    
    movsd 160(%rsp), %xmm5
    movsd %xmm5, (%rbx, %rcx)
    
    movsd 168(%rsp), %xmm5
    movsd %xmm5, (%r15, %rcx)
    
    inc %r10d
    jmp .Lvar_loop
    
.Lend_vars:
    inc %r9d
    jmp .Lcell_loop
    
.Lend_cells:
    # Apply density and pressure minimums
    xor %r9d, %r9d
.Lmin_loop:
    cmp %r9d, %r12d
    jge .Lend_min_loop
    
    mov %r9, %rax
    imul $7, %rax
    imul $8, %rax
    
    # qm[7*i + 0] = max(smalldens, rho)
    movsd (%r15, %rax), %xmm0
    movsd 0(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%r15, %rax)
    
    # qp[7*i + 0] = max(smalldens, rho)
    movsd (%rbx, %rax), %xmm0
    movsd 0(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%rbx, %rax)
    
    # qm[7*i + 4] = max(smallpres, p)
    movsd 32(%r15, %rax), %xmm0
    movsd 8(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 32(%r15, %rax)
    
    # qp[7*i + 4] = max(smallpres, p)
    movsd 32(%rbx, %rax), %xmm0
    movsd 8(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 32(%rbx, %rax)
    
    inc %r9d
    jmp .Lmin_loop
    
.Lend_min_loop:
    addq $256, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.section .rodata
.align 8
.LC0: .double 0.333333333333333
.LC1: .double 1.166666666666667
.LC2: .double 1.833333333333333
.LC3: .double 0.166666666666667
.LC3_neg: .double -0.166666666666667
.LC4: .double 0.833333333333333
.LC5: .double 2.0
.LC6: .double 1.083333333333333
.LC7: .double 4.0
.LC8: .double 3.0
.LC9: .double 0.25
.LC10: .double 1e-36
.LC11: .double 1.0
.LC12: .double 0.1
.LC13: .double 0.6
.LC14: .double 0.3
.LC15: .double 0.3
.align 16
.LC_abs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
