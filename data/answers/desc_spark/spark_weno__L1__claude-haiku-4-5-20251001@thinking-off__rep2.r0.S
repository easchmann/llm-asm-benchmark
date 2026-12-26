.globl spark_weno

.section .rodata
.align 32
const_13_12: .double 1.0833333333333333  # 13/12
const_1_4: .double 0.25                  # 1/4
const_1_6: .double 0.16666666666666666   # 1/6
const_2_6: .double 0.33333333333333333   # 2/6
const_5_6: .double 0.83333333333333333   # 5/6
const_11_6: .double 1.8333333333333333   # 11/6
const_7_6: .double 1.1666666666666667    # 7/6
const_eps: .double 1.0e-36
const_d_right: .double 0.1, 0.6, 0.3    # d1, d2, d3 for right face
const_d_left: .double 0.3, 0.6, 0.1     # d1, d2, d3 for left face

.text
spark_weno:
    # rdi = n
    # rsi = q
    # rdx = flat
    # rcx = smalldens
    # r8 = smallpres
    # r9 = qm
    # [rsp+8] = qp (via stack)
    
    push %rbp
    mov %rsp, %rbp
    sub $128, %rsp           # Local variables space
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = q
    mov %rdx, %r14           # r14 = flat
    mov %r9, %r15            # r15 = qm
    movsd %rcx, -8(%rbp)     # -8(%rbp) = smalldens
    movsd %r8, -16(%rbp)     # -16(%rbp) = smallpres
    mov 16(%rbp), %rbx       # rbx = qp
    
    xor %r10, %r10           # r10 = i (cell counter)
    
.loop_cells:
    cmp %r12, %r10
    jge .done_cells
    
    movsd (%r14,%r10,8), %xmm15  # xmm15 = f = flat[i]
    
    # Process 7 variables per cell
    xor %r11, %r11           # r11 = v (variable counter)
    
.loop_vars:
    cmp $7, %r11
    jge .next_cell
    
    # Calculate stencil indices for cell i
    # s0 = q[7*(i-2+2)+v] = q[7*i+v]
    # s1 = q[7*(i-1+2)+v] = q[7*(i+1)+v]
    # s2 = q[7*(i+2)+v] = q[7*(i+2)+v]
    # s3 = q[7*(i+1+2)+v] = q[7*(i+3)+v]
    # s4 = q[7*(i+2+2)+v] = q[7*(i+4)+v]
    
    mov %r10, %rax
    sub $2, %rax
    imul $7, %rax
    add %r11, %rax
    movsd (%r13,%rax,8), %xmm0  # s0
    
    mov %r10, %rax
    sub $1, %rax
    imul $7, %rax
    add %r11, %rax
    movsd (%r13,%rax,8), %xmm1  # s1
    
    mov %r10, %rax
    imul $7, %rax
    add %r11, %rax
    movsd (%r13,%rax,8), %xmm2  # s2
    
    mov %r10, %rax
    add $1, %rax
    imul $7, %rax
    add %r11, %rax
    movsd (%r13,%rax,8), %xmm3  # s3
    
    mov %r10, %rax
    add $2, %rax
    imul $7, %rax
    add %r11, %rax
    movsd (%r13,%rax,8), %xmm4  # s4
    
    # Calculate b1, b2, b3 (smoothness indicators)
    
    # b1 = 13/12 * (s0 - 2*s1 + s2)^2 + 1/4 * (s0 - 4*s1 + 3*s2)^2
    movsd %xmm0, %xmm5
    mulsd const_2_6(%rip), %xmm5
    subsd %xmm5, %xmm1        # xmm1 = s0 - 2*s1
    addsd %xmm2, %xmm1        # xmm1 = s0 - 2*s1 + s2
    movsd %xmm1, %xmm5
    mulsd %xmm5, %xmm5        # (s0 - 2*s1 + s2)^2
    mulsd const_13_12(%rip), %xmm5
    
    movsd %xmm0, %xmm6
    mulsd const_1_4(%rip), %xmm6  # Need different approach
    
    # Recalculate more carefully
    movsd %xmm0, %xmm5        # s0
    movsd %xmm1, %xmm6        # s1 (reload)
    mov %r10, %rax
    sub $1, %rax
    imul $7, %rax
    add %r11, %rax
    movsd (%r13,%rax,8), %xmm6  # s1
    
    movsd %xmm5, %xmm7        # s0
    movsd const_2_6(%rip), %xmm8
    mulsd %xmm6, %xmm8        # 2*s1
    subsd %xmm8, %xmm7        # s0 - 2*s1
    addsd %xmm2, %xmm7        # s0 - 2*s1 + s2
    movsd %xmm7, %xmm8
    mulsd %xmm8, %xmm8        # (s0 - 2*s1 + s2)^2
    
    movsd const_13_12(%rip), %xmm9
    mulsd %xmm8, %xmm9
    
    # s0 - 4*s1 + 3*s2
    movsd %xmm5, %xmm8
    movsd %xmm6, %xmm10
    mulsd const_1_4(%rip), %xmm10  # 4*s1 (need 4)
    movsd $4.0, %xmm10
    mulsd %xmm6, %xmm10
    subsd %xmm10, %xmm8
    movsd $3.0, %xmm10
    mulsd %xmm2, %xmm10
    addsd %xmm10, %xmm8
    mulsd %xmm8, %xmm8        # (s0 - 4*s1 + 3*s2)^2
    movsd const_1_4(%rip), %xmm10
    mulsd %xmm8, %xmm10
    addsd %xmm10, %xmm9       # b1 complete
    
    movsd %xmm9, -24(%rbp)    # Save b1
    
    # b2 = 13/12 * (s1 - 2*s2 + s3)^2 + 1/4 * (s1 - s3)^2
    movsd %xmm6, %xmm8
    movsd $2.0, %xmm10
    mulsd %xmm2, %xmm10
    subsd %xmm10, %xmm8
    addsd %xmm3, %xmm8
    movsd %xmm8, %xmm10
    mulsd %xmm10, %xmm10      # (s1 - 2*s2 + s3)^2
    movsd const_13_12(%rip), %xmm11
    mulsd %xmm10, %xmm11
    
    movsd %xmm6, %xmm10
    subsd %xmm3, %xmm10       # s1 - s3
    mulsd %xmm10, %xmm10      # (s1 - s3)^2
    movsd const_1_4(%rip), %xmm12
    mulsd %xmm10, %xmm12
    addsd %xmm12, %xmm11      # b2 complete
    
    movsd %xmm11, -32(%rbp)   # Save b2
    
    # b3 = 13/12 * (s2 - 2*s3 + s4)^2 + 1/4 * (3*s2 - 4*s3 + s4)^2
    movsd %xmm2, %xmm8
    movsd $2.0, %xmm10
    mulsd %xmm3, %xmm10
    subsd %xmm10, %xmm8
    addsd %xmm4, %xmm8
    movsd %xmm8, %xmm10
    mulsd %xmm10, %xmm10      # (s2 - 2*s3 + s4)^2
    movsd const_13_12(%rip), %xmm11
    mulsd %xmm10, %xmm11
    
    movsd $3.0, %xmm10
    mulsd %xmm2, %xmm10       # 3*s2
    movsd $4.0, %xmm12
    mulsd %xmm3, %xmm12       # 4*s3
    subsd %xmm12, %xmm10
    addsd %xmm4, %xmm10       # 3*s2 - 4*s3 + s4
    mulsd %xmm10, %xmm10      # (3*s2 - 4*s3 + s4)^2
    movsd const_1_4(%rip), %xmm12
    mulsd %xmm10, %xmm12
    addsd %xmm12, %xmm11      # b3 complete
    
    movsd %xmm11, -40(%rbp)   # Save b3
    
    # tau = |b1 - b3|
    movsd -24(%rbp), %xmm9
    movsd -40(%rbp), %xmm11
    subsd %xmm11, %xmm9
    movsd %xmm9, %xmm10
    cmpsd $1, %xmm10, %xmm10
    andpd %xmm9, %xmm10
    movsd const_eps(%rip), %xmm12
    addsd %xmm12, %xmm10      # Absolute value not quite right, use different approach
    
    movsd -24(%rbp), %xmm9
    movsd -40(%rbp), %xmm11
    subsd %xmm11, %xmm9       # b1 - b3
    movapd %xmm9, %xmm10
    xorpd %xmm13, %xmm13
    cmpsd $1, %xmm9, %xmm13
    movsd $-1.0, %xmm12
    andpd %xmm12, %xmm13
    orpd %xmm13, %xmm9        # Simple absolute value via sign bit
    
    # Actually use standard absolute value
    movsd -24(%rbp), %xmm9
    movsd -40(%rbp), %xmm11
    subsd %xmm11, %xmm9
    movsd %xmm9, %xmm10
    movsd $0.0, %xmm11
    cmpltsd %xmm10, %xmm11
    movsd $-1.0, %xmm12
    andpd %xmm11, %xmm12
    xorpd %xmm12, %xmm10      # tau = |b1 - b3|
    
    movsd %xmm10, -48(%rbp)   # Save tau
    
    # Compute weights for right face
    # c1 = 1 + tau / (b1 + eps)
    movsd -24(%rbp), %xmm9
    addsd const_eps(%rip), %xmm9
    movsd -48(%rbp), %xmm10
    divsd %xmm9, %xmm10
    movsd $1.0, %xmm11
    addsd %xmm10, %xmm11      # c1
    movsd %xmm11, -56(%rbp)
    
    # c2 = 1 + tau / (b2 + eps)
    movsd -32(%rbp), %xmm9
    addsd const_eps(%rip), %xmm9
    movsd -48(%rbp), %xmm10
    divsd %xmm9, %xmm10
    movsd $1.0, %xmm11
    addsd %xmm10, %xmm11      # c2
    movsd %xmm11, -64(%rbp)
    
    # c3 = 1 + tau / (b3 + eps)
    movsd -40(%rbp), %xmm9
    addsd const_eps(%rip), %xmm9
    movsd -48(%rbp), %xmm10
    divsd %xmm9, %xmm10
    movsd $1.0, %xmm11
    addsd %xmm10, %xmm11      # c3
    movsd %xmm11, -72(%rbp)
    
    # Right face: a_k = d_k * c_k, d = (0.1, 0.6, 0.3)
    movsd $0.1, %xmm9
    movsd -56(%rbp), %xmm10
    mulsd %xmm9, %xmm10       # a1
    
    movsd $0.6, %xmm9
    movsd -64(%rbp), %xmm11
    mulsd %xmm9, %xmm11       # a2
    
    movsd $0.3, %xmm9
    movsd -72(%rbp), %xmm12
    mulsd %xmm9, %xmm12       # a3
    
    movsd %xmm10, -80(%rbp)   # Save a1 (right)
    movsd %xmm11, -88(%rbp)   # Save a2 (right)
    movsd %xmm12, -96(%rbp)   # Save a3 (right)
    
    # Sum = a1 + a2 + a3
    addsd %xmm11, %xmm10
    addsd %xmm12, %xmm10
    
    # Weights w_k = a_k / sum
    movsd -80(%rbp), %xmm9
    divsd %xmm10, %xmm9       # w1
    
    movsd -88(%rbp), %xmm11
    divsd %xmm10, %xmm11      # w2
    
    movsd -96(%rbp), %xmm12
    divsd %xmm10, %xmm12      # w3
    
    # Right face value r = w1*(2*s0-7*s1+11*s2)/6 + w2*(-s1+5*s2+2*s3)/6 + w3*(2*s2+5*s3-s4)/6
    # Stencil 1: (2*s0 - 7*s1 + 11*s2) / 6
    movsd $2.0, %xmm13
    mulsd %xmm0, %xmm13       # 2*s0
    movsd $7.0, %xmm14
    mulsd %xmm6, %xmm14       # 7*s1
    subsd %xmm14, %xmm13
    movsd $11.0, %xmm14
    mulsd %xmm2, %xmm14       # 11*s2
    addsd %xmm14, %xmm13
    movsd const_1_6(%rip), %xmm14
    mulsd %xmm14, %xmm13      # divide by 6
    mulsd %xmm9, %xmm13       # w1 * stencil1
    movsd %xmm13, -104(%rbp)
    
    # Stencil 2: (-s1 + 5*s2 + 2*s3) / 6
    movsd %xmm6, %xmm13
    xorpd %xmm14, %xmm14
    subsd %xmm13, %xmm14      # -s1
    movsd $5.0, %xmm13
    mulsd %xmm2, %xmm13       # 5*s2
    addsd %xmm13, %xmm14
    movsd $2.0, %xmm13
    mulsd %xmm3, %xmm13       # 2*s3
    addsd %xmm13, %xmm14
    movsd const_1_6(%rip), %xmm13
    mulsd %xmm13, %xmm14
    mulsd %xmm11, %xmm14      # w2 * stencil2
    movsd -104(%rbp), %xmm13
    addsd %xmm14, %xmm13
    movsd %xmm13, -104(%rbp)
    
    # Stencil 3: (2*s2 + 5*s3 - s4) / 6
    movsd $2.0, %xmm13
    mulsd %xmm2, %xmm13       # 2*s2
    movsd $5.0, %xmm14
    mulsd %xmm3, %xmm14       # 5*s3
    addsd %xmm14, %xmm13
    subsd %xmm4, %xmm13       # -s4
    movsd const_1_6(%rip), %xmm14
    mulsd %xmm14, %xmm13
    mulsd %xmm12, %xmm13      # w3 * stencil3
    movsd -104(%rbp), %xmm14
    addsd %xmm13, %xmm14      # r value
    
    # r = f*r + (1-f)*s2
    movsd %xmm14, %xmm13      # r
    mulsd %xmm15, %xmm13      # f*r
    movsd $1.0, %xmm14
    subsd %xmm15, %xmm14      # 1-f
    movsd %xmm2, %xmm10
    mulsd %xmm14, %xmm10      # (1-f)*s2
    addsd %xmm10, %xmm13      # final r
    movsd %xmm13, -112(%rbp)  # Save r (right value qp)
    
    # Left face: a_k = d_k * c_k, d = (0.3, 0.6, 0.1)
    movsd $0.3, %xmm9
    movsd -56(%rbp), %xmm10
    mulsd %xmm9, %xmm10       # a1
    
    movsd $0.6, %xmm9
    movsd -64(%rbp), %xmm11
    mulsd %xmm9, %xmm11       # a2
    
    movsd $0.1, %xmm9
    movsd -72(%rbp), %xmm12
    mulsd %xmm9, %xmm12       # a3
    
    movsd %xmm10, -80(%rbp)
    movsd %xmm11, -88(%rbp)
    movsd %xmm12, -96(%rbp)
    
    addsd %xmm11, %xmm10
    addsd %xmm12, %xmm10
    
    movsd -80(%rbp), %xmm9
    divsd %xmm10, %xmm9       # w1
    
    movsd -88(%rbp), %xmm11
    divsd %xmm10, %xmm11      # w2
    
    movsd -96(%rbp), %xmm12
    divsd %xmm10, %xmm12      # w3
    
    # Left face value l = w1*(-s0+5*s1+2*s2)/6 + w2*(2*s1+5*s2-s3)/6 + w3*(11*s2-7*s3+2*s4)/6
    # Stencil 1: (-s0 + 5*s1 + 2*s2) / 6
    movsd %xmm0, %xmm13
    xorpd %xmm14, %xmm14
    subsd %xmm13, %xmm14      # -s0
    movsd $5.0, %xmm13
    mulsd %xmm6, %xmm13       # 5*s1
    addsd %xmm13, %xmm14
    movsd $2.0, %xmm13
    mulsd %xmm2, %xmm13       # 2*s2
    addsd %xmm13, %xmm14
    movsd const_1_6(%rip), %xmm13
    mulsd %xmm13, %xmm14
    mulsd %xmm9, %xmm14       # w1 * stencil1
    movsd %xmm14, -104(%rbp)
    
    # Stencil 2: (2*s1 + 5*s2 - s3) / 6
    movsd $2.0, %xmm13
    mulsd %xmm6, %xmm13       # 2*s1
    movsd $5.0, %xmm14
    mulsd %xmm2, %xmm14       # 5*s2
    addsd %xmm14, %xmm13
    subsd %xmm3, %xmm13       # -s3
    movsd const_1_6(%rip), %xmm14
    mulsd %xmm14, %xmm13
    mulsd %xmm11, %xmm13      # w2 * stencil2
    movsd -104(%rbp), %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm14, -104(%rbp)
    
    # Stencil 3: (11*s2 - 7*s3 + 2*s4) / 6
    movsd $11.0, %xmm13
    mulsd %xmm2, %xmm13       # 11*s2
    movsd $7.0, %xmm14
    mulsd %xmm3, %xmm14       # 7*s3
    subsd %xmm14, %xmm13
    movsd $2.0, %xmm14
    mulsd %xmm4, %xmm14       # 2*s4
    addsd %xmm14, %xmm13
    movsd const_1_6(%rip), %xmm14
    mulsd %xmm14, %xmm13
    mulsd %xmm12, %xmm13      # w3 * stencil3
    movsd -104(%rbp), %xmm14
    addsd %xmm13, %xmm14      # l value
    
    # l = f*l + (1-f)*s2
    movsd %xmm14, %xmm13      # l
    mulsd %xmm15, %xmm13      # f*l
    movsd $1.0, %xmm14
    subsd %xmm15, %xmm14      # 1-f
    movsd %xmm2, %xmm10
    mulsd %xmm14, %xmm10      # (1-f)*s2
    addsd %xmm10, %xmm13      # final l
    movsd %xmm13, -120(%rbp)  # Save l (left value qm)
    
    # Apply monotonicity constraint
    # if (r - s2) * (s2 - l) <= 0: r = s2; l = s2
    movsd -112(%rbp), %xmm9   # r
    movsd %xmm2, %xmm10       # s2
    subsd %xmm10, %xmm9       # r - s2
    
    movsd %xmm2, %xmm11       # s2
    movsd -120(%rbp), %xmm12  # l
    subsd %xmm12, %xmm11      # s2 - l
    
    mulsd %xmm11, %xmm9       # (r-s2)*(s2-l)
    
    xorpd %xmm10, %xmm10
    cmpsd $2, %xmm9, %xmm10   # (r-s2)*(s2-l) <= 0?
    
    movsd %xmm2, %xmm11       # s2
    andpd %xmm10, %xmm11      # Keep s2 if true
    
    movsd -112(%rbp), %xmm12
    movsd %xmm2, %xmm13
    subsd %xmm12, %xmm13
    orpd %xmm10, %xmm13
    movsd %xmm13, %xmm12      # Keep r if false
    
    # Actually need to handle the conditional properly
    movsd -112(%rbp), %xmm9   # r
    movsd -120(%rbp), %xmm10  # l
    movsd %xmm2, %xmm11       # s2
    
    movsd -112(%rbp), %xmm12
    subsd %xmm2, %xmm12       # r - s2
    movsd %xmm2, %xmm13
    subsd -120(%rbp), %xmm13  # s2 - l
    mulsd %xmm13, %xmm12      # (r-s2)*(s2-l)
    
    xorpd %xmm13, %xmm13
    cmpsd $2, %xmm12, %xmm13  # if (r-s2)*(s2-l) <= 0
    
    movapd %xmm13, %xmm14
    movsd %xmm11, %xmm15_
    andpd %xmm13, %xmm11      # mask & s2
    andnpd %xmm13, %xmm9      # ~mask & r
    orpd %xmm11, %xmm9        # (mask & s2) | (~mask & r)
    
    andpd %xmm13, %xmm10      # mask & s2
    movsd -120(%rbp), %xmm14
    andnpd %xmm13, %xmm14     # ~mask & l
    orpd %xmm10, %xmm14       # (mask & s2) | (~mask & l)
    
    movsd %xmm9, -112(%rbp)   # Save final r
    movsd %xmm14, -120(%rbp)  # Save final l
    
    # Store qp[7*i+v] = r and qm[7*i+v] = l
    mov %r10, %rax
    imul $7, %rax
    add %r11, %rax
    
    movsd -112(%rbp), %xmm9
    movsd %xmm9, (%rbx,%rax,8)  # qp[7*i+v] = r
    
    movsd -120(%rbp), %xmm9
    movsd %xmm9, (%r15,%rax,8)  # qm[7*i+v] = l
    
    inc %r11
    jmp .loop_vars
    
.next_cell:
    # Apply density and pressure floor for cell i
    mov %r10, %rax
    imul $7, %rax
    
    # qm[7*i+0] = max(qm[7*i+0], smalldens)
    movsd (%r15,%rax,8), %xmm9
    movsd -8(%rbp), %xmm10
    maxsd %xmm10, %xmm9
    movsd %xmm9, (%r15,%rax,8)
    
    # qp[7*i+0] = max(qp[7*i+0], smalldens)
    movsd (%rbx,%rax,8), %xmm9
    movsd -8(%rbp), %xmm10
    maxsd %xmm10, %xmm9
    movsd %xmm9, (%rbx,%rax,8)
    
    # qm[7*i+4] = max(qm[7*i+4], smallpres) (pressure is index 4)
    mov %rax, %rcx
    add $4, %rcx
    movsd (%r15,%rcx,8), %xmm9
    movsd -16(%rbp), %xmm10
    maxsd %xmm10, %xmm9
    movsd %xmm9, (%r15,%rcx,8)
    
    # qp[7*i+4] = max(qp[7*i+4], smallpres)
    movsd (%rbx,%rcx,8), %xmm9
    movsd -16(%rbp), %xmm10
    maxsd %xmm10, %xmm9
    movsd %xmm9, (%rbx,%rcx,8)
    
    inc %r10
    jmp .loop_cells
    
.done_cells:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret
