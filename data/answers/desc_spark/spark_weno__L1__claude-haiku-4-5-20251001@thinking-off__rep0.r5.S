.globl spark_weno
.text
.align 16

spark_weno:
    # Arguments:
    # rdi = n (long)
    # rsi = q (const double *)
    # rdx = flat (const double *)
    # xmm0 = smalldens (double)
    # xmm1 = smallpres (double)
    # r8 = qm (double *)
    # r9 = qp (double *)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $272, %rsp
    and $-16, %rsp
    
    # Save smalldens and smallpres
    movsd %xmm0, -8(%rbp)
    movsd %xmm1, -16(%rbp)
    
    xor %r11, %r11           # i = 0
    
.for_i:
    cmp %rdi, %r11
    jge .end_i
    
    # Load flat[i]
    movsd (%rdx,%r11,8), %xmm15
    
    xor %r12, %r12           # v = 0
    
.for_v:
    cmp $7, %r12
    jge .next_i
    
    # Calculate indices for s0, s1, s2, s3, s4
    # Cell -2 to n+1 stored in q[7*(cell_index+2)+var]
    # s0 from cell i-2: q[7*(i-2+2)+v] = q[7*i+v]
    mov %r11, %rax
    imul $7, %rax
    add %r12, %rax
    movsd (%rsi,%rax,8), %xmm3      # s0
    
    # s1 from cell i-1: q[7*(i-1+2)+v] = q[7*(i+1)+v]
    mov %r11, %rax
    add $1, %rax
    imul $7, %rax
    add %r12, %rax
    movsd (%rsi,%rax,8), %xmm4      # s1
    
    # s2 from cell i: q[7*(i+2)+v]
    mov %r11, %rax
    add $2, %rax
    imul $7, %rax
    add %r12, %rax
    movsd (%rsi,%rax,8), %xmm5      # s2
    
    # s3 from cell i+1: q[7*(i+3)+v]
    mov %r11, %rax
    add $3, %rax
    imul $7, %rax
    add %r12, %rax
    movsd (%rsi,%rax,8), %xmm6      # s3
    
    # s4 from cell i+2: q[7*(i+4)+v]
    mov %r11, %rax
    add $4, %rax
    imul $7, %rax
    add %r12, %rax
    movsd (%rsi,%rax,8), %xmm7      # s4
    
    # Calculate b1: 13/12 * (s0 - 2*s1 + s2)^2 + 1/4 * (s0 - 4*s1 + 3*s2)^2
    # First part: (s0 - 2*s1 + s2)^2
    movsd %xmm3, %xmm8
    movsd %xmm4, %xmm9
    addsd %xmm9, %xmm9       # 2*s1
    subsd %xmm9, %xmm8       # s0 - 2*s1
    addsd %xmm5, %xmm8       # s0 - 2*s1 + s2
    mulsd %xmm8, %xmm8       # (s0 - 2*s1 + s2)^2
    movsd %xmm8, %xmm10      # save for b1
    
    # Second part: (s0 - 4*s1 + 3*s2)^2
    movsd %xmm3, %xmm8
    movsd %xmm4, %xmm9
    addsd %xmm9, %xmm9
    addsd %xmm9, %xmm9       # 4*s1
    subsd %xmm9, %xmm8       # s0 - 4*s1
    movsd %xmm5, %xmm9
    addsd %xmm9, %xmm9
    addsd %xmm9, %xmm9       # 2*s2
    addsd %xmm5, %xmm9       # 3*s2
    addsd %xmm9, %xmm8       # s0 - 4*s1 + 3*s2
    mulsd %xmm8, %xmm8       # (s0 - 4*s1 + 3*s2)^2
    
    # b1 = 13/12 * first + 1/4 * second
    movsd .LC0(%rip), %xmm0  # 13/12
    mulsd %xmm10, %xmm0
    movsd .LC1(%rip), %xmm1  # 1/4
    mulsd %xmm8, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -32(%rbp)   # b1
    
    # Calculate b2: 13/12 * (s1 - 2*s2 + s3)^2 + 1/4 * (s1 - s3)^2
    movsd %xmm4, %xmm8
    movsd %xmm5, %xmm9
    addsd %xmm9, %xmm9       # 2*s2
    subsd %xmm9, %xmm8       # s1 - 2*s2
    addsd %xmm6, %xmm8       # s1 - 2*s2 + s3
    mulsd %xmm8, %xmm8
    movsd %xmm8, %xmm10      # save for b2
    
    movsd %xmm4, %xmm8
    subsd %xmm6, %xmm8       # s1 - s3
    mulsd %xmm8, %xmm8
    
    movsd .LC0(%rip), %xmm0
    mulsd %xmm10, %xmm0
    movsd .LC1(%rip), %xmm1
    mulsd %xmm8, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -40(%rbp)   # b2
    
    # Calculate b3: 13/12 * (s2 - 2*s3 + s4)^2 + 1/4 * (3*s2 - 4*s3 + s4)^2
    movsd %xmm5, %xmm8
    movsd %xmm6, %xmm9
    addsd %xmm9, %xmm9       # 2*s3
    subsd %xmm9, %xmm8       # s2 - 2*s3
    addsd %xmm7, %xmm8       # s2 - 2*s3 + s4
    mulsd %xmm8, %xmm8
    movsd %xmm8, %xmm10      # save for b3
    
    movsd %xmm5, %xmm8
    addsd %xmm8, %xmm8
    addsd %xmm5, %xmm8       # 3*s2
    movsd %xmm6, %xmm9
    addsd %xmm9, %xmm9
    addsd %xmm9, %xmm9       # 4*s3
    subsd %xmm9, %xmm8       # 3*s2 - 4*s3
    addsd %xmm7, %xmm8       # 3*s2 - 4*s3 + s4
    mulsd %xmm8, %xmm8
    
    movsd .LC0(%rip), %xmm0
    mulsd %xmm10, %xmm0
    movsd .LC1(%rip), %xmm1
    mulsd %xmm8, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -48(%rbp)   # b3
    
    # Calculate tau = |b1 - b3|
    movsd -32(%rbp), %xmm8
    movsd -48(%rbp), %xmm9
    subsd %xmm9, %xmm8
    movsd .LC2(%rip), %xmm9
    andpd %xmm9, %xmm8
    movsd %xmm8, -56(%rbp)   # tau
    
    # Calculate c_k values
    movsd -32(%rbp), %xmm8   # b1
    movsd -40(%rbp), %xmm9   # b2
    movsd -48(%rbp), %xmm10  # b3
    movsd -56(%rbp), %xmm11  # tau
    movsd .LC3(%rip), %xmm12 # 1e-36
    movsd .LC4(%rip), %xmm13 # 1.0
    
    # c1 = 1 + tau / (b1 + 1e-36)
    movsd %xmm8, %xmm0
    addsd %xmm12, %xmm0
    movsd %xmm11, %xmm1
    divsd %xmm0, %xmm1
    addsd %xmm13, %xmm1
    movsd %xmm1, -64(%rbp)   # c1
    
    # c2 = 1 + tau / (b2 + 1e-36)
    movsd %xmm9, %xmm0
    addsd %xmm12, %xmm0
    movsd %xmm11, %xmm1
    divsd %xmm0, %xmm1
    addsd %xmm13, %xmm1
    movsd %xmm1, -72(%rbp)   # c2
    
    # c3 = 1 + tau / (b3 + 1e-36)
    movsd %xmm10, %xmm0
    addsd %xmm12, %xmm0
    movsd %xmm11, %xmm1
    divsd %xmm0, %xmm1
    addsd %xmm13, %xmm1
    movsd %xmm1, -80(%rbp)   # c3
    
    # Right face: d = (0.1, 0.6, 0.3)
    movsd .LC5(%rip), %xmm0  # 0.1
    movsd -64(%rbp), %xmm1
    mulsd %xmm0, %xmm1       # a1 = 0.1 * c1
    
    movsd .LC6(%rip), %xmm0  # 0.6
    movsd -72(%rbp), %xmm2
    mulsd %xmm0, %xmm2       # a2 = 0.6 * c2
    
    movsd .LC7(%rip), %xmm0  # 0.3
    movsd -80(%rbp), %xmm3
    mulsd %xmm0, %xmm3       # a3 = 0.3 * c3
    
    # Sum for normalization
    movsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0       # sum = a1 + a2 + a3
    
    # w1 = a1 / sum
    movsd %xmm1, %xmm1
    divsd %xmm0, %xmm1
    # w2 = a2 / sum
    movsd %xmm2, %xmm2
    divsd %xmm0, %xmm2
    # w3 = a3 / sum
    movsd %xmm3, %xmm3
    divsd %xmm0, %xmm3
    
    # Right stencil: r = w1 * (2*s0 - 7*s1 + 11*s2)/6 + w2 * (-s1 + 5*s2 + 2*s3)/6 + w3 * (2*s2 + 5*s3 - s4)/6
    # Term 1: (2*s0 - 7*s1 + 11*s2)/6
    movsd %xmm3, %xmm4       # save s0
    movsd %xmm4, %xmm0
    addsd %xmm0, %xmm0       # 2*s0
    movsd %xmm4, %xmm8
    mov $7, %r13
    cvtsi2sd %r13, %xmm10
    mulsd %xmm10, %xmm8      # 7*s1
    subsd %xmm8, %xmm0
    movsd %xmm5, %xmm8
    mov $11, %r13
    cvtsi2sd %r13, %xmm10
    mulsd %xmm10, %xmm8      # 11*s2
    addsd %xmm8, %xmm0
    movsd .LC9(%rip), %xmm8
    divsd %xmm8, %xmm0       # divide by 6
    mulsd %xmm1, %xmm0       # multiply by w1
    
    # Term 2: (-s1 + 5*s2 + 2*s3)/6
    movsd %xmm4, %xmm8
    xorpd %xmm10, %xmm10
    subsd %xmm8, %xmm10      # -s1
    movsd %xmm5, %xmm8
    mov $5, %r13
    cvtsi2sd %r13, %xmm11
    mulsd %xmm11, %xmm8      # 5*s2
    addsd %xmm8, %xmm10
    movsd %xmm6, %xmm8
    addsd %xmm8, %xmm8       # 2*s3
    addsd %xmm8, %xmm10
    movsd .LC9(%rip), %xmm8
    divsd %xmm8, %xmm10
    mulsd %xmm2, %xmm10      # multiply by w2
    addsd %xmm10, %xmm0
    
    # Term 3: (2*s2 + 5*s3 - s4)/6
    movsd %xmm5, %xmm8
    addsd %xmm8, %xmm8       # 2*s2
    movsd %xmm6, %xmm10
    mov $5, %r13
    cvtsi2sd %r13, %xmm11
    mulsd %xmm11, %xmm10     # 5*s3
    addsd %xmm10, %xmm8
    subsd %xmm7, %xmm8       # -s4
    movsd .LC9(%rip), %xmm10
    divsd %xmm10, %xmm8
    mulsd %xmm3, %xmm8       # multiply by w3
    addsd %xmm8, %xmm0
    
    movsd %xmm0, -88(%rbp)   # r_right
    
    # Left face: d = (0.3, 0.6, 0.1)
    movsd .LC7(%rip), %xmm0  # 0.3
    movsd -64(%rbp), %xmm1
    mulsd %xmm0, %xmm1       # a1 = 0.3 * c1
    
    movsd .LC6(%rip), %xmm0  # 0.6
    movsd -72(%rbp), %xmm2
    mulsd %xmm0, %xmm2       # a2 = 0.6 * c2
    
    movsd .LC5(%rip), %xmm0  # 0.1
    movsd -80(%rbp), %xmm3
    mulsd %xmm0, %xmm3       # a3 = 0.1 * c3
    
    # Sum for normalization
    movsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    
    # w1 = a1 / sum
    movsd %xmm1, %xmm1
    divsd %xmm0, %xmm1
    # w2 = a2 / sum
    movsd %xmm2, %xmm2
    divsd %xmm0, %xmm2
    # w3 = a3 / sum
    movsd %xmm3, %xmm3
    divsd %xmm0, %xmm3
    
    # Left stencil: l = w1 * (-s0 + 5*s1 + 2*s2)/6 + w2 * (2*s1 + 5*s2 - s3)/6 + w3 * (11*s2 - 7*s3 + 2*s4)/6
    # Term 1: (-s0 + 5*s1 + 2*s2)/6
    movsd %xmm3, %xmm4
    xorpd %xmm0, %xmm0
    subsd %xmm4, %xmm0       # -s0
    movsd %xmm4, %xmm8
    mov $5, %r13
    cvtsi2sd %r13, %xmm10
    mulsd %xmm10, %xmm8      # 5*s1
    addsd %xmm8, %xmm0
    movsd %xmm5, %xmm8
    addsd %xmm8, %xmm8       # 2*s2
    addsd %xmm8, %xmm0
    movsd .LC9(%rip), %xmm8
    divsd %xmm8, %xmm0
    mulsd %xmm1, %xmm0
    
    # Term 2: (2*s1 + 5*s2 - s3)/6
    movsd %xmm4, %xmm8
    addsd %xmm8, %xmm8       # 2*s1
    movsd %xmm5, %xmm10
    mov $5, %r13
    cvtsi2sd %r13, %xmm11
    mulsd %xmm11, %xmm10     # 5*s2
    addsd %xmm10, %xmm8
    subsd %xmm6, %xmm8       # -s3
    movsd .LC9(%rip), %xmm10
    divsd %xmm10, %xmm8
    mulsd %xmm2, %xmm8
    addsd %xmm8, %xmm0
    
    # Term 3: (11*s2 - 7*s3 + 2*s4)/6
    movsd %xmm5, %xmm8
    mov $11, %r13
    cvtsi2sd %r13, %xmm10
    mulsd %xmm10, %xmm8      # 11*s2
    movsd %xmm6, %xmm10
    mov $7, %r13
    cvtsi2sd %r13, %xmm11
    mulsd %xmm11, %xmm10     # 7*s3
    subsd %xmm10, %xmm8
    movsd %xmm7, %xmm10
    addsd %xmm10, %xmm10     # 2*s4
    addsd %xmm10, %xmm8
    movsd .LC9(%rip), %xmm10
    divsd %xmm10, %xmm8
    mulsd %xmm3, %xmm8
    addsd %xmm8, %xmm0
    
    movsd %xmm0, -96(%rbp)   # l_left
    
    # Apply flatness: r = f*r + (1-f)*s2, l = f*l + (1-f)*s2
    movsd -88(%rbp), %xmm0   # r
    movsd -96(%rbp), %xmm1   # l
    movsd %xmm5, %xmm2       # s2
    
    movsd .LC4(%rip), %xmm3  # 1.0
    subsd %xmm15, %xmm3      # (1 - f)
    
    mulsd %xmm15, %xmm0      # f * r
    movsd %xmm2, %xmm4
    mulsd %xmm3, %xmm4       # (1-f) * s2
    addsd %xmm4, %xmm0
    
    mulsd %xmm15, %xmm1      # f * l
    movsd %xmm2, %xmm4
    mulsd %xmm3, %xmm4       # (1-f) * s2
    addsd %xmm4, %xmm1
    
    # Check monotonicity: if (r - s2) * (s2 - l) <= 0: r = s2, l = s2
    movsd %xmm0, %xmm4
    subsd %xmm2, %xmm4       # r - s2
    movsd %xmm2, %xmm8
    subsd %xmm1, %xmm8       # s2 - l
    mulsd %xmm8, %xmm4       # (r - s2) * (s2 - l)
    
    xorpd %xmm8, %xmm8
    comisd %xmm8, %xmm4
    jg .skip_limit
    
    movsd %xmm2, %xmm0
    movsd %xmm2, %xmm1
    
.skip_limit:
    # Store qp[7*i+v] = r and qm[7*i+v] = l
    mov %r11, %rax
    imul $7, %rax
    add %r12, %rax
    
    movsd %xmm0, (%r9,%rax,8)  # qp
    movsd %xmm1, (%r8,%rax,8)  # qm
    
    inc %r12
    jmp .for_v
    
.next_i:
    # Apply density and pressure limits
    mov %r11, %rax
    imul $7, %rax
    
    # Check qm density (index 0)
    movsd (%r8,%rax,8), %xmm0
    movsd -8(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%r8,%rax,8)
    
    # Check qp density (index 0)
    movsd (%r9,%rax,8), %xmm0
    movsd -8(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%r9,%rax,8)
    
    # Check qm pressure (index 4)
    mov %r11, %rax
    imul $7, %rax
    add $4, %rax
    movsd (%r8,%rax,8), %xmm0
    movsd -16(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%r8,%rax,8)
    
    # Check qp pressure (index 4)
    movsd (%r9,%rax,8), %xmm0
    movsd -16(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%r9,%rax,8)
    
    inc %r11
    jmp .for_i
    
.end_i:
    add $272, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.data
.align 8
.LC0: .double 1.083333333333333  # 13/12
.LC1: .double 0.25               # 1/4
.LC2: .quad 0x7fffffffffffffff   # absolute value mask
.LC3: .double 1e-36
.LC4: .double 1.0
.LC5: .double 0.1
.LC6: .double 0.6
.LC7: .double 0.3
.LC9: .double 6.0
