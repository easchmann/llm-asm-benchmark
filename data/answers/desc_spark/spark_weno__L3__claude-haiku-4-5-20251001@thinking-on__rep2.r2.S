.data
.align 8
.Lconst:
    .double 1.0833333333333333  # 0: 13/12
    .double 0.25                # 8: 1/4
    .double 1e-36               # 16: 1e-36
    .double 0.16666666666667    # 24: 1/6
    .double 0.1                 # 32: 0.1
    .double 0.6                 # 40: 0.6
    .double 0.3                 # 48: 0.3
    .double 1.0                 # 56: 1.0
    .double 2.0                 # 64: 2.0
    .double 3.0                 # 72: 3.0
    .double 4.0                 # 80: 4.0
    .double 5.0                 # 88: 5.0
    .double 6.0                 # 96: 6.0
    .double 7.0                 # 104: 7.0
    .double 11.0                # 112: 11.0

.text
.globl spark_weno
spark_weno:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $200, %rsp
    
    lea .Lconst(%rip), %r15
    
    movsd %xmm0, -168(%rbp)
    movsd %xmm1, -176(%rbp)
    
    test %rdi, %rdi
    jle .Lexit
    
    xor %r12, %r12
.Li_loop:
    cmp %r12, %rdi
    jge .Li_loop_end
    
    xor %r13, %r13
.Lv_loop:
    cmp $7, %r13
    jge .Lv_loop_end
    
    mov %r12, %rax
    imul $7, %rax
    add %r13, %rax
    
    movsd 0(%rsi,%rax,8), %xmm0
    movsd 56(%rsi,%rax,8), %xmm1
    movsd 112(%rsi,%rax,8), %xmm2
    movsd 168(%rsi,%rax,8), %xmm3
    movsd 224(%rsi,%rax,8), %xmm4
    
    movsd %xmm0, -8(%rbp)
    movsd %xmm1, -16(%rbp)
    movsd %xmm2, -24(%rbp)
    movsd %xmm3, -32(%rbp)
    movsd %xmm4, -40(%rbp)
    
    # Compute b1 = 13/12 * (s0 - 2*s1 + s2)^2 + 1/4 * (s0 - 4*s1 + 3*s2)^2
    movsd -8(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    movsd -24(%rbp), %xmm2
    
    movsd %xmm0, %xmm5
    movsd 64(%r15), %xmm6
    movsd %xmm1, %xmm7
    mulsd %xmm6, %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    mulsd 0(%r15), %xmm5
    
    movsd %xmm0, %xmm6
    movsd 80(%r15), %xmm7
    movsd %xmm1, %xmm8
    mulsd %xmm7, %xmm8
    subsd %xmm8, %xmm6
    movsd 72(%r15), %xmm7
    movsd %xmm2, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm6
    mulsd %xmm6, %xmm6
    mulsd 8(%r15), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -48(%rbp)
    
    # Compute b2 = 13/12 * (s1 - 2*s2 + s3)^2 + 1/4 * (s1 - s3)^2
    movsd -16(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    movsd -32(%rbp), %xmm2
    
    movsd %xmm0, %xmm5
    movsd 64(%r15), %xmm6
    movsd %xmm1, %xmm7
    mulsd %xmm6, %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    mulsd 0(%r15), %xmm5
    
    movsd %xmm0, %xmm6
    subsd %xmm2, %xmm6
    mulsd %xmm6, %xmm6
    mulsd 8(%r15), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -56(%rbp)
    
    # Compute b3 = 13/12 * (s2 - 2*s3 + s4)^2 + 1/4 * (3*s2 - 4*s3 + s4)^2
    movsd -24(%rbp), %xmm0
    movsd -32(%rbp), %xmm1
    movsd -40(%rbp), %xmm2
    
    movsd %xmm0, %xmm5
    movsd 64(%r15), %xmm6
    movsd %xmm1, %xmm7
    mulsd %xmm6, %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    mulsd 0(%r15), %xmm5
    
    movsd %xmm0, %xmm6
    movsd 72(%r15), %xmm7
    mulsd %xmm7, %xmm6
    movsd %xmm1, %xmm7
    movsd 80(%r15), %xmm8
    mulsd %xmm8, %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm2, %xmm6
    mulsd %xmm6, %xmm6
    mulsd 8(%r15), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -64(%rbp)
    
    # Compute tau = |b1 - b3|
    movsd -48(%rbp), %xmm0
    movsd -64(%rbp), %xmm1
    subsd %xmm1, %xmm0
    
    xor %eax, %eax
    cvtsi2sd %eax, %xmm1
    comisd %xmm1, %xmm0
    jae .Ltau_pos
    subsd %xmm0, %xmm1
    movsd %xmm1, %xmm0
.Ltau_pos:
    movsd %xmm0, -72(%rbp)
    
    # Compute c1, c2, c3
    movsd 16(%r15), %xmm0
    movsd -48(%rbp), %xmm1
    addsd %xmm0, %xmm1
    movsd -72(%rbp), %xmm2
    divsd %xmm1, %xmm2
    addsd 56(%r15), %xmm2
    movsd %xmm2, -80(%rbp)
    
    movsd 16(%r15), %xmm0
    movsd -56(%rbp), %xmm1
    addsd %xmm0, %xmm1
    movsd -72(%rbp), %xmm2
    divsd %xmm1, %xmm2
    addsd 56(%r15), %xmm2
    movsd %xmm2, -88(%rbp)
    
    movsd 16(%r15), %xmm0
    movsd -64(%rbp), %xmm1
    addsd %xmm0, %xmm1
    movsd -72(%rbp), %xmm2
    divsd %xmm1, %xmm2
    addsd 56(%r15), %xmm2
    movsd %xmm2, -96(%rbp)
    
    # Right face candidates
    movsd -8(%rbp), %xmm0
    movsd 64(%r15), %xmm1
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movsd -16(%rbp), %xmm1
    movsd 104(%r15), %xmm3
    movsd %xmm1, %xmm4
    mulsd %xmm3, %xmm4
    subsd %xmm4, %xmm2
    movsd -24(%rbp), %xmm1
    movsd 112(%r15), %xmm3
    movsd %xmm1, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    movsd 96(%r15), %xmm1
    divsd %xmm1, %xmm2
    movsd %xmm2, -104(%rbp)
    
    xor %eax, %eax
    cvtsi2sd %eax, %xmm0
    movsd -16(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -24(%rbp), %xmm1
    movsd 88(%r15), %xmm2
    movsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm0
    movsd -32(%rbp), %xmm1
    movsd 64(%r15), %xmm2
    movsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm0
    movsd 96(%r15), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -112(%rbp)
    
    movsd -24(%rbp), %xmm0
    movsd 64(%r15), %xmm1
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movsd -32(%rbp), %xmm1
    movsd 88(%r15), %xmm3
    movsd %xmm1, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    movsd -40(%rbp), %xmm1
    subsd %xmm1, %xmm2
    movsd 96(%r15), %xmm1
    divsd %xmm1, %xmm2
    movsd %xmm2, -120(%rbp)
    
    # Left face candidates
    xor %eax, %eax
    cvtsi2sd %eax, %xmm0
    movsd -8(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -16(%rbp), %xmm1
    movsd 88(%r15), %xmm2
    movsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm0
    movsd -24(%rbp), %xmm1
    movsd 64(%r15), %xmm2
    movsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm0
    movsd 96(%r15), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -128(%rbp)
    
    movsd -16(%rbp), %xmm0
    movsd 64(%r15), %xmm1
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movsd -24(%rbp), %xmm1
    movsd 88(%r15), %xmm3
    movsd %xmm1, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    movsd -32(%rbp), %xmm1
    subsd %xmm1, %xmm2
    movsd 96(%r15), %xmm1
    divsd %xmm1, %xmm2
    movsd %xmm2, -136(%rbp)
    
    movsd -24(%rbp), %xmm0
    movsd 112(%r15), %xmm1
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movsd -32(%rbp), %xmm1
    movsd 104(%r15), %xmm3
    movsd %xmm1, %xmm4
    mulsd %xmm3, %xmm4
    subsd %xmm4, %xmm2
    movsd -40(%rbp), %xmm1
    movsd 64(%r15), %xmm3
    movsd %xmm1, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    movsd 96(%r15), %xmm1
    divsd %xmm1, %xmm2
    movsd %xmm2, -144(%rbp)
    
    # Weight sum for right
    movsd -80(%rbp), %xmm0
    movsd 32(%r15), %xmm1
    mulsd %xmm1, %xmm0
    movsd -88(%rbp), %xmm1
    movsd 40(%r15), %xmm2
    movsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm0
    movsd -96(%rbp), %xmm1
    movsd 48(%r15), %xmm2
    movsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm0
    movsd %xmm0, %xmm7
    
    # Weighted right
    movsd -80(%rbp), %xmm0
    movsd 32(%r15), %xmm1
    mulsd %xmm1, %xmm0
    movsd -104(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    
    movsd -88(%rbp), %xmm1
    movsd 40(%r15), %xmm2
    movsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3
    movsd -112(%rbp), %xmm2
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm0
    
    movsd -96(%rbp), %xmm1
    movsd 48(%r15), %xmm2
    movsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3
    movsd -120(%rbp), %xmm2
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm0
    
    divsd %xmm7, %xmm0
    movsd %xmm0, -152(%rbp)
    
    # Weight sum for left
    movsd -80(%rbp), %xmm0
    movsd 48(%r15), %xmm1
    mulsd %xmm1, %xmm0
    movsd -88(%rbp), %xmm1
    movsd 40(%r15), %xmm2
    movsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm0
    movsd -96(%rbp), %xmm1
    movsd 32(%r15), %xmm2
    movsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm0
    movsd %xmm0, %xmm7
    
    # Weighted left
    movsd -80(%rbp), %xmm0
    movsd 48(%r15), %xmm1
    mulsd %xmm1, %xmm0
    movsd -128(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    
    movsd -88(%rbp), %xmm1
    movsd 40(%r15), %xmm2
    movsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3
    movsd -136(%rbp), %xmm2
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm0
    
    movsd -96(%rbp), %xmm1
    movsd 32(%r15), %xmm2
    movsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3
    movsd -144(%rbp), %xmm2
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm0
    
    divsd %xmm7, %xmm0
    movsd %xmm0, -160(%rbp)
    
    # Mix with flat[i] - BEFORE monotonicity check
    movsd (%rdx,%r12,8), %xmm0  # flat[i]
    
    movsd -152(%rbp), %xmm1     # qp_weno
    movsd -24(%rbp), %xmm2      # s2
    movsd 56(%r15), %xmm3       # 1.0
    subsd %xmm0, %xmm3          # 1 - flat[i]
    movsd %xmm2, %xmm4          # s2
    mulsd %xmm3, %xmm4          # (1 - flat[i]) * s2
    movsd %xmm1, %xmm3          # qp_weno
    mulsd %xmm0, %xmm3          # flat[i] * qp_weno
    addsd %xmm4, %xmm3          # flat[i] * qp_weno + (1 - flat[i]) * s2
    movsd %xmm3, -152(%rbp)     # store back
    
    movsd -160(%rbp), %xmm1     # qm_weno
    movsd -24(%rbp), %xmm2      # s2
    movsd 56(%r15), %xmm3       # 1.0
    subsd %xmm0, %xmm3          # 1 - flat[i]
    movsd %xmm2, %xmm4          # s2
    mulsd %xmm3, %xmm4          # (1 - flat[i]) * s2
    movsd %xmm1, %xmm3          # qm_weno
    mulsd %xmm0, %xmm3          # flat[i] * qm_weno
    addsd %xmm4, %xmm3          # flat[i] * qm_weno + (1 - flat[i]) * s2
    movsd %xmm3, -160(%rbp)     # store back
    
    # Monotonicity check - AFTER mixing
    movsd -152(%rbp), %xmm0     # qp (right)
    movsd -24(%rbp), %xmm1      # s2
    subsd %xmm1, %xmm0          # qp - s2
    
    movsd -24(%rbp), %xmm1      # s2
    movsd -160(%rbp), %xmm2     # qm (left)
    subsd %xmm2, %xmm1          # s2 - qm
    
    mulsd %xmm1, %xmm0          # (qp - s2) * (s2 - qm)
    
    xor %eax, %eax
    cvtsi2sd %eax, %xmm1
    comisd %xmm1, %xmm0
    ja .Lmono_ok
    
    movsd -24(%rbp), %xmm0
    movsd %xmm0, -152(%rbp)
    movsd %xmm0, -160(%rbp)
    
.Lmono_ok:
    # Store results
    mov %r12, %rax
    imul $7, %rax
    add %r13, %rax
    
    movsd -160(%rbp), %xmm0
    movsd %xmm0, (%r8,%rax,8)
    
    movsd -152(%rbp), %xmm0
    movsd %xmm0, (%r9,%rax,8)
    
    inc %r13
    jmp .Lv_loop
    
.Lv_loop_end:
    # Apply constraints
    mov %r12, %rax
    imul $7, %rax
    
    movsd -168(%rbp), %xmm0
    
    movsd (%r8,%rax,8), %xmm1
    comisd %xmm0, %xmm1
    jae .Lq1
    movsd %xmm0, (%r8,%rax,8)
.Lq1:
    movsd (%r9,%rax,8), %xmm1
    comisd %xmm0, %xmm1
    jae .Lq2
    movsd %xmm0, (%r9,%rax,8)
.Lq2:
    movsd -176(%rbp), %xmm0
    mov %rax, %rbx
    add $4, %rbx
    
    movsd (%r8,%rbx,8), %xmm1
    comisd %xmm0, %xmm1
    jae .Lq3
    movsd %xmm0, (%r8,%rbx,8)
.Lq3:
    movsd (%r9,%rbx,8), %xmm1
    comisd %xmm0, %xmm1
    jae .Lq4
    movsd %xmm0, (%r9,%rbx,8)
.Lq4:
    inc %r12
    jmp .Li_loop
    
.Li_loop_end:
.Lexit:
    add $200, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
