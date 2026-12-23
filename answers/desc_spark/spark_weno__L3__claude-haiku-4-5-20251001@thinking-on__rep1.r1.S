.globl spark_weno

.data
const_1: .double 1.0
const_2: .double 2.0
const_3: .double 3.0
const_4: .double 4.0
const_5: .double 5.0
const_7: .double 7.0
const_11: .double 11.0
const_neg1: .double -1.0
const_13_12: .double 1.08333333333333
const_1_4: .double 0.25
const_1_6: .double 0.16666666666667
const_0_1: .double 0.1
const_0_3: .double 0.3
const_0_6: .double 0.6
const_1_eps: .double 1e-36

.text
spark_weno:
    pushq %rbp
    movq %rsp, %rbp
    subq $256, %rsp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %r12            # n
    movq %rsi, %r13            # q
    movq %rdx, %r14            # flat
    movsd %xmm0, -8(%rbp)      # smalldens
    movsd %xmm1, -16(%rbp)     # smallpres
    movq %r8, %r15             # qm
    movq %r9, %rbx             # qp
    
    xorq %r10, %r10
.cell_loop:
    cmpq %r12, %r10
    jge .done
    
    xorq %r11, %r11
.var_loop:
    cmpq $7, %r11
    jge .cell_done
    
    # Load 5 stencil values for cell i-2 to i+2
    # In q array: cell j is at index 7*(j+2) + v, so for cell i:
    # cell i-2 is at 7*i + v, cell i-1 at 7*(i+1) + v, etc.
    
    movq %r10, %rax
    imulq $7, %rax
    addq %r11, %rax
    movsd (%r13, %rax, 8), %xmm2   # s0
    
    movq %r10, %rax
    addq $1, %rax
    imulq $7, %rax
    addq %r11, %rax
    movsd (%r13, %rax, 8), %xmm3   # s1
    
    movq %r10, %rax
    addq $2, %rax
    imulq $7, %rax
    addq %r11, %rax
    movsd (%r13, %rax, 8), %xmm4   # s2
    
    movq %r10, %rax
    addq $3, %rax
    imulq $7, %rax
    addq %r11, %rax
    movsd (%r13, %rax, 8), %xmm5   # s3
    
    movq %r10, %rax
    addq $4, %rax
    imulq $7, %rax
    addq %r11, %rax
    movsd (%r13, %rax, 8), %xmm6   # s4
    
    # Compute b1 = 13/12 (s0 - 2*s1 + s2)^2 + 1/4 (s0 - 4*s1 + 3*s2)^2
    movsd %xmm2, %xmm7
    movsd %xmm3, %xmm8
    mulsd const_2(%rip), %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm4, %xmm7
    movsd %xmm7, %xmm8
    mulsd %xmm8, %xmm8
    mulsd const_13_12(%rip), %xmm8
    
    movsd %xmm2, %xmm7
    movsd %xmm3, %xmm9
    mulsd const_4(%rip), %xmm9
    subsd %xmm9, %xmm7
    movsd %xmm4, %xmm9
    mulsd const_3(%rip), %xmm9
    addsd %xmm9, %xmm7
    movsd %xmm7, %xmm9
    mulsd %xmm9, %xmm9
    mulsd const_1_4(%rip), %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm8, -24(%rbp)        # b1
    
    # Compute b2 = 13/12 (s1 - 2*s2 + s3)^2 + 1/4 (s1 - s3)^2
    movsd %xmm3, %xmm7
    movsd %xmm4, %xmm8
    mulsd const_2(%rip), %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm5, %xmm7
    movsd %xmm7, %xmm8
    mulsd %xmm8, %xmm8
    mulsd const_13_12(%rip), %xmm8
    
    movsd %xmm3, %xmm7
    subsd %xmm5, %xmm7
    movsd %xmm7, %xmm9
    mulsd %xmm9, %xmm9
    mulsd const_1_4(%rip), %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm8, -32(%rbp)        # b2
    
    # Compute b3 = 13/12 (s2 - 2*s3 + s4)^2 + 1/4 (3*s2 - 4*s3 + s4)^2
    movsd %xmm4, %xmm7
    movsd %xmm5, %xmm8
    mulsd const_2(%rip), %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, %xmm8
    mulsd %xmm8, %xmm8
    mulsd const_13_12(%rip), %xmm8
    
    movsd %xmm4, %xmm7
    mulsd const_3(%rip), %xmm7
    movsd %xmm5, %xmm9
    mulsd const_4(%rip), %xmm9
    subsd %xmm9, %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, %xmm9
    mulsd %xmm9, %xmm9
    mulsd const_1_4(%rip), %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm8, -40(%rbp)        # b3
    
    # Compute tau = |b1 - b3|
    movsd -24(%rbp), %xmm7
    subsd -40(%rbp), %xmm7
    xorpd %xmm8, %xmm8
    comisd %xmm8, %xmm7
    jae .tau_positive
    mulsd const_neg1(%rip), %xmm7
.tau_positive:
    movsd %xmm7, -48(%rbp)        # tau
    
    # Compute c1 = 1 + tau / (b1 + 1e-36)
    movsd -24(%rbp), %xmm7
    addsd const_1_eps(%rip), %xmm7
    movsd -48(%rbp), %xmm8
    divsd %xmm7, %xmm8
    addsd const_1(%rip), %xmm8
    movsd %xmm8, -56(%rbp)        # c1
    
    # Compute c2 = 1 + tau / (b2 + 1e-36)
    movsd -32(%rbp), %xmm7
    addsd const_1_eps(%rip), %xmm7
    movsd -48(%rbp), %xmm8
    divsd %xmm7, %xmm8
    addsd const_1(%rip), %xmm8
    movsd %xmm8, -64(%rbp)        # c2
    
    # Compute c3 = 1 + tau / (b3 + 1e-36)
    movsd -40(%rbp), %xmm7
    addsd const_1_eps(%rip), %xmm7
    movsd -48(%rbp), %xmm8
    divsd %xmm7, %xmm8
    addsd const_1(%rip), %xmm8
    movsd %xmm8, -72(%rbp)        # c3
    
    # Right face candidate 1: (2*s0 - 7*s1 + 11*s2) / 6
    movsd %xmm2, %xmm7
    mulsd const_2(%rip), %xmm7
    movsd %xmm3, %xmm8
    mulsd const_7(%rip), %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm4, %xmm8
    mulsd const_11(%rip), %xmm8
    addsd %xmm8, %xmm7
    mulsd const_1_6(%rip), %xmm7
    movsd %xmm7, -80(%rbp)        # r1
    
    # Right face candidate 2: (-s1 + 5*s2 + 2*s3) / 6
    movsd %xmm3, %xmm7
    mulsd const_neg1(%rip), %xmm7
    movsd %xmm4, %xmm8
    mulsd const_5(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm5, %xmm8
    mulsd const_2(%rip), %xmm8
    addsd %xmm8, %xmm7
    mulsd const_1_6(%rip), %xmm7
    movsd %xmm7, -88(%rbp)        # r2
    
    # Right face candidate 3: (2*s2 + 5*s3 - s4) / 6
    movsd %xmm4, %xmm7
    mulsd const_2(%rip), %xmm7
    movsd %xmm5, %xmm8
    mulsd const_5(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm6, %xmm8
    mulsd const_neg1(%rip), %xmm8
    addsd %xmm8, %xmm7
    mulsd const_1_6(%rip), %xmm7
    movsd %xmm7, -96(%rbp)        # r3
    
    # Right face weighted sum normalization
    movsd const_0_1(%rip), %xmm7
    mulsd -56(%rbp), %xmm7
    movsd const_0_6(%rip), %xmm8
    mulsd -64(%rbp), %xmm8
    addsd %xmm8, %xmm7
    movsd const_0_3(%rip), %xmm8
    mulsd -72(%rbp), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, -104(%rbp)       # weight sum
    
    # Right face weighted value
    movsd -80(%rbp), %xmm7
    movsd const_0_1(%rip), %xmm8
    mulsd -56(%rbp), %xmm8
    mulsd %xmm8, %xmm7
    
    movsd -88(%rbp), %xmm8
    movsd const_0_6(%rip), %xmm9
    mulsd -64(%rbp), %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm7
    
    movsd -96(%rbp), %xmm8
    movsd const_0_3(%rip), %xmm9
    mulsd -72(%rbp), %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm7
    
    divsd -104(%rbp), %xmm7
    movsd %xmm7, -112(%rbp)       # qp value
    
    # Left face candidate 1: (-s0 + 5*s1 + 2*s2) / 6
    movsd %xmm2, %xmm7
    mulsd const_neg1(%rip), %xmm7
    movsd %xmm3, %xmm8
    mulsd const_5(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm4, %xmm8
    mulsd const_2(%rip), %xmm8
    addsd %xmm8, %xmm7
    mulsd const_1_6(%rip), %xmm7
    movsd %xmm7, -120(%rbp)       # l1
    
    # Left face candidate 2: (2*s1 + 5*s2 - s3) / 6
    movsd %xmm3, %xmm7
    mulsd const_2(%rip), %xmm7
    movsd %xmm4, %xmm8
    mulsd const_5(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm5, %xmm8
    mulsd const_neg1(%rip), %xmm8
    addsd %xmm8, %xmm7
    mulsd const_1_6(%rip), %xmm7
    movsd %xmm7, -128(%rbp)       # l2
    
    # Left face candidate 3: (11*s2 - 7*s3 + 2*s4) / 6
    movsd %xmm4, %xmm7
    mulsd const_11(%rip), %xmm7
    movsd %xmm5, %xmm8
    mulsd const_7(%rip), %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm6, %xmm8
    mulsd const_2(%rip), %xmm8
    addsd %xmm8, %xmm7
    mulsd const_1_6(%rip), %xmm7
    movsd %xmm7, -136(%rbp)       # l3
    
    # Left face weighted sum normalization
    movsd const_0_3(%rip), %xmm7
    mulsd -56(%rbp), %xmm7
    movsd const_0_6(%rip), %xmm8
    mulsd -64(%rbp), %xmm8
    addsd %xmm8, %xmm7
    movsd const_0_1(%rip), %xmm8
    mulsd -72(%rbp), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, -144(%rbp)       # weight sum
    
    # Left face weighted value
    movsd -120(%rbp), %xmm7
    movsd const_0_3(%rip), %xmm8
    mulsd -56(%rbp), %xmm8
    mulsd %xmm8, %xmm7
    
    movsd -128(%rbp), %xmm8
    movsd const_0_6(%rip), %xmm9
    mulsd -64(%rbp), %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm7
    
    movsd -136(%rbp), %xmm8
    movsd const_0_1(%rip), %xmm9
    mulsd -72(%rbp), %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm7
    
    divsd -144(%rbp), %xmm7
    movsd %xmm7, -152(%rbp)       # qm value
    
    # Mix with flatness
    movq %r10, %rax
    movsd (%r14, %rax, 8), %xmm7  # flat[i]
    
    movsd -112(%rbp), %xmm8       # qp
    mulsd %xmm7, %xmm8
    movsd const_1(%rip), %xmm9
    subsd %xmm7, %xmm9
    mulsd %xmm4, %xmm9             # s2
    addsd %xmm9, %xmm8
    movsd %xmm8, -160(%rbp)
    
    movsd -152(%rbp), %xmm8       # qm
    mulsd %xmm7, %xmm8
    movsd const_1(%rip), %xmm9
    subsd %xmm7, %xmm9
    mulsd %xmm4, %xmm9             # s2
    addsd %xmm9, %xmm8
    movsd %xmm8, -168(%rbp)
    
    # Store results
    movq %r10, %rax
    imulq $7, %rax
    addq %r11, %rax
    
    movsd -160(%rbp), %xmm7
    movsd %xmm7, (%r15, %rax, 8)
    
    movsd -168(%rbp), %xmm7
    movsd %xmm7, (%rbx, %rax, 8)
    
    incq %r11
    jmp .var_loop
    
.cell_done:
    # Monotonicity check on variable 0 (density)
    movq %r10, %rax
    imulq $7, %rax
    movsd (%r15, %rax, 8), %xmm0   # qm density
    
    movq %r10, %rcx
    addq $2, %rcx
    imulq $7, %rcx
    movsd (%r13, %rcx, 8), %xmm1   # s2 density
    
    movsd (%rbx, %rax, 8), %xmm2   # qp density
    
    movsd %xmm2, %xmm3
    subsd %xmm1, %xmm3             # qp - s2
    movsd %xmm1, %xmm4
    subsd %xmm0, %xmm4             # s2 - qm
    mulsd %xmm4, %xmm3
    xorpd %xmm4, %xmm4
    comisd %xmm4, %xmm3
    ja .after_mono
    
    # Monotonicity fails, copy s2 to all variables at both faces
    xorq %r11, %r11
.mono_loop:
    cmpq $7, %r11
    jge .after_mono
    
    movq %r10, %rcx
    addq $2, %rcx
    imulq $7, %rcx
    addq %r11, %rcx
    movsd (%r13, %rcx, 8), %xmm0
    
    movq %r10, %rcx
    imulq $7, %rcx
    addq %r11, %rcx
    
    movsd %xmm0, (%r15, %rcx, 8)
    movsd %xmm0, (%rbx, %rcx, 8)
    
    incq %r11
    jmp .mono_loop
    
.after_mono:
    # Floor density (variable 0)
    movq %r10, %rax
    imulq $7, %rax
    
    movsd (%r15, %rax, 8), %xmm0
    movsd -8(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jae .qm_d_ok
    movsd %xmm1, (%r15, %rax, 8)
.qm_d_ok:
    
    movsd (%rbx, %rax, 8), %xmm0
    movsd -8(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jae .qp_d_ok
    movsd %xmm1, (%rbx, %rax, 8)
.qp_d_ok:
    
    # Floor pressure (variable 4)
    movq %r10, %rax
    imulq $7, %rax
    addq $4, %rax
    
    movsd (%r15, %rax, 8), %xmm0
    movsd -16(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jae .qm_p_ok
    movsd %xmm1, (%r15, %rax, 8)
.qm_p_ok:
    
    movsd (%rbx, %rax, 8), %xmm0
    movsd -16(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jae .qp_p_ok
    movsd %xmm1, (%rbx, %rax, 8)
.qp_p_ok:
    
    incq %r10
    jmp .cell_loop
    
.done:
    addq $256, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq
