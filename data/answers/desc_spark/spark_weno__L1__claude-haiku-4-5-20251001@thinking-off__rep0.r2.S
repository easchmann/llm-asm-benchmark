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
    
    push rbp
    mov %rsp, %rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub $256, %rsp
    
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
    # s0 = q[7*(i-2+2)+v] = q[7*i+v]
    mov %r11, %rax
    imul $7, %rax
    add %r12, %rax
    movsd (%rsi,%rax,8), %xmm3      # s0
    
    # s1 = q[7*(i-1+2)+v] = q[7*(i+1)+v]
    mov %r11, %rax
    add $1, %rax
    imul $7, %rax
    add %r12, %rax
    movsd (%rsi,%rax,8), %xmm4      # s1
    
    # s2 = q[7*(i+2)+v] = q[7*(i+2)+v]
    mov %r11, %rax
    add $2, %rax
    imul $7, %rax
    add %r12, %rax
    movsd (%rsi,%rax,8), %xmm5      # s2
    
    # s3 = q[7*(i+1+2)+v] = q[7*(i+3)+v]
    mov %r11, %rax
    add $3, %rax
    imul $7, %rax
    add %r12, %rax
    movsd (%rsi,%rax,8), %xmm6      # s3
    
    # s4 = q[7*(i+2+2)+v] = q[7*(i+4)+v]
    mov %r11, %rax
    add $4, %rax
    imul $7, %rax
    add %r12, %rax
    movsd (%rsi,%rax,8), %xmm7      # s4
    
    # Calculate b1: 13/12 * (s0 - 2*s1 + s2)^2 + 1/4 * (s0 - 4*s1 + 3*s2)^2
    movsd %xmm3, %xmm8
    movsd %xmm4, %xmm9
    movsd %xmm5, %xmm10
    
    # First part: s0 - 2*s1 + s2
    movsd %xmm9, %xmm11
    addsd %xmm11, %xmm11     # 2*s1
    subsd %xmm11, %xmm8      # s0 - 2*s1
    addsd %xmm10, %xmm8      # s0 - 2*s1 + s2
    movsd %xmm8, %xmm11
    mulsd %xmm11, %xmm11     # (s0 - 2*s1 + s2)^2
    
    # Second part: s0 - 4*s1 + 3*s2
    movsd %xmm3, %xmm8
    movsd %xmm4, %xmm12
    addsd %xmm12, %xmm12
    addsd %xmm12, %xmm12     # 4*s1
    subsd %xmm12, %xmm8      # s0 - 4*s1
    movsd %xmm5, %xmm12
    addsd %xmm12, %xmm12
    addsd %xmm12, %xmm12     # 2*s2
    addsd %xmm5, %xmm12      # 3*s2
    addsd %xmm12, %xmm8      # s0 - 4*s1 + 3*s2
    movsd %xmm8, %xmm12
    mulsd %xmm12, %xmm12     # (s0 - 4*s1 + 3*s2)^2
    
    # b1 = 13/12 * first + 1/4 * second
    movsd %xmm11, %xmm0
    mov $0x3ff0aaaa, %rax
    mov $0xaaaaaaab, %rcx
    shl $32, %rcx
    or %rcx, %rax
    movq %rax, %xmm13
    mulsd %xmm13, %xmm0      # 13/12 * first
    
    movsd %xmm12, %xmm1
    mov $0x3fc0000000000000, %rax
    movq %rax, %xmm13
    mulsd %xmm13, %xmm1      # 1/4 * second
    
    addsd %xmm1, %xmm0
    movsd %xmm0, -32(%rbp)   # b1
    
    # Calculate b2: 13/12 * (s1 - 2*s2 + s3)^2 + 1/4 * (s1 - s3)^2
    movsd %xmm4, %xmm8
    movsd %xmm5, %xmm9
    movsd %xmm6, %xmm10
    
    # First part: s1 - 2*s2 + s3
    movsd %xmm9, %xmm11
    addsd %xmm11, %xmm11     # 2*s2
    subsd %xmm11, %xmm8      # s1 - 2*s2
    addsd %xmm10, %xmm8      # s1 - 2*s2 + s3
    movsd %xmm8, %xmm11
    mulsd %xmm11, %xmm11     # (s1 - 2*s2 + s3)^2
    
    # Second part: s1 - s3
    movsd %xmm4, %xmm8
    subsd %xmm6, %xmm8
    movsd %xmm8, %xmm12
    mulsd %xmm12, %xmm12     # (s1 - s3)^2
    
    # b2 = 13/12 * first + 1/4 * second
    movsd %xmm11, %xmm0
    mov $0x3ff0aaaa, %rax
    mov $0xaaaaaaab, %rcx
    shl $32, %rcx
    or %rcx, %rax
    movq %rax, %xmm13
    mulsd %xmm13, %xmm0
    
    movsd %xmm12, %xmm1
    mov $0x3fc0000000000000, %rax
    movq %rax, %xmm13
    mulsd %xmm13, %xmm1
    
    addsd %xmm1, %xmm0
    movsd %xmm0, -40(%rbp)   # b2
    
    # Calculate b3: 13/12 * (s2 - 2*s3 + s4)^2 + 1/4 * (3*s2 - 4*s3 + s4)^2
    movsd %xmm5, %xmm8
    movsd %xmm6, %xmm9
    movsd %xmm7, %xmm10
    
    # First part: s2 - 2*s3 + s4
    movsd %xmm9, %xmm11
    addsd %xmm11, %xmm11     # 2*s3
    subsd %xmm11, %xmm8      # s2 - 2*s3
    addsd %xmm10, %xmm8      # s2 - 2*s3 + s4
    movsd %xmm8, %xmm11
    mulsd %xmm11, %xmm11     # (s2 - 2*s3 + s4)^2
    
    # Second part: 3*s2 - 4*s3 + s4
    movsd %xmm5, %xmm8
    addsd %xmm8, %xmm8
    addsd %xmm5, %xmm8       # 3*s2
    movsd %xmm6, %xmm12
    addsd %xmm12, %xmm12
    addsd %xmm12, %xmm12     # 4*s3
    subsd %xmm12, %xmm8      # 3*s2 - 4*s3
    addsd %xmm7, %xmm8       # 3*s2 - 4*s3 + s4
    movsd %xmm8, %xmm12
    mulsd %xmm12, %xmm12     # (3*s2 - 4*s3 + s4)^2
    
    # b3 = 13/12 * first + 1/4 * second
    movsd %xmm11, %xmm0
    mov $0x3ff0aaaa, %rax
    mov $0xaaaaaaab, %rcx
    shl $32, %rcx
    or %rcx, %rax
    movq %rax, %xmm13
    mulsd %xmm13, %xmm0
    
    movsd %xmm12, %xmm1
    mov $0x3fc0000000000000, %rax
    movq %rax, %xmm13
    mulsd %xmm13, %xmm1
    
    addsd %xmm1, %xmm0
    movsd %xmm0, -48(%rbp)   # b3
    
    # Calculate tau = |b1 - b3|
    movsd -32(%rbp), %xmm8
    movsd -48(%rbp), %xmm9
    subsd %xmm9, %xmm8
    mov $0x7fffffffffffffff, %rax
    movq %rax, %xmm9
    andpd %xmm9, %xmm8
    movsd %xmm8, -56(%rbp)   # tau
    
    # Calculate c_k values
    movsd -32(%rbp), %xmm8   # b1
    movsd -40(%rbp), %xmm9   # b2
    movsd -48(%rbp), %xmm10  # b3
    movsd -56(%rbp), %xmm11  # tau
    mov $0x3100000000000000, %rax
    movq %rax, %xmm12        # 1e-36
    
    # c1 = 1 + tau / (b1 + 1e-36)
    addsd %xmm12, %xmm8
    movsd %xmm11, %xmm0
    divsd %xmm8, %xmm0
    mov $0x3ff0000000000000, %rax
    movq %rax, %xmm13
    addsd %xmm13, %xmm0
    movsd %xmm0, -64(%rbp)   # c1
    
    # c2 = 1 + tau / (b2 + 1e-36)
    addsd %xmm12, %xmm9
    movsd %xmm11, %xmm0
    divsd %xmm9, %xmm0
    mov $0x3ff0000000000000, %rax
    movq %rax, %xmm13
    addsd %xmm13, %xmm0
    movsd %xmm0, -72(%rbp)   # c2
    
    # c3 = 1 + tau / (b3 + 1e-36)
    addsd %xmm12, %xmm10
    movsd %xmm11, %xmm0
    divsd %xmm10, %xmm0
    mov $0x3ff0000000000000, %rax
    movq %rax, %xmm13
    addsd %xmm13, %xmm0
    movsd %xmm0, -80(%rbp)   # c3
    
    # Right face: d = (0.1, 0.6, 0.3)
    mov $0x3fb999999999999a, %rax
    movq %rax, %xmm8         # 0.1
    movsd -64(%rbp), %xmm0
    mulsd %xmm8, %xmm0       # a1 = 0.1 * c1
    
    mov $0x3fe3333333333333, %rax
    movq %rax, %xmm9         # 0.6
    movsd -72(%rbp), %xmm1
    mulsd %xmm9, %xmm1       # a2 = 0.6 * c2
    
    mov $0x3fd3333333333333, %rax
    movq %rax, %xmm10        # 0.3
    movsd -80(%rbp), %xmm2
    mulsd %xmm10, %xmm2      # a3 = 0.3 * c3
    
    # Sum for normalization
    movsd %xmm0, %xmm11
    addsd %xmm1, %xmm11
    addsd %xmm2, %xmm11
    
    # w1 = a1 / sum, w2 = a2 / sum, w3 = a3 / sum
    movsd %xmm0, %xmm0
    divsd %xmm11, %xmm0
    movsd %xmm1, %xmm1
    divsd %xmm11, %xmm1
    movsd %xmm2, %xmm2
    divsd %xmm11, %xmm2
    
    # Right stencil: r = w1 * (2*s0 - 7*s1 + 11*s2)/6 + w2 * (-s1 + 5*s2 + 2*s3)/6 + w3 * (2*s2 + 5*s3 - s4)/6
    # Term 1: w1 * (2*s0 - 7*s1 + 11*s2)/6
    movsd %xmm3, %xmm8
    addsd %xmm8, %xmm8       # 2*s0
    movsd %xmm4, %xmm12
    addsd %xmm12, %xmm12
    addsd %xmm12, %xmm12
    addsd %xmm12, %xmm12
    addsd %xmm12, %xmm12
    addsd %xmm12, %xmm12
    addsd %xmm12, %xmm12     # 7*s1
    subsd %xmm12, %xmm8
    movsd %xmm5, %xmm12
    addsd %xmm12, %xmm12
    addsd %xmm12, %xmm12
    addsd %xmm12, %xmm12
    addsd %xmm12, %xmm12
    addsd %xmm12, %xmm12
    addsd %xmm12, %xmm12
    addsd %xmm12, %xmm12
    addsd %xmm12, %xmm12
    addsd %xmm12, %xmm12
    addsd %xmm12, %xmm12
    addsd %xmm5, %xmm12      # 11*s2
    addsd %xmm12, %xmm8
    mov $0x4018000000000000, %rax
    movq %rax, %xmm13        # 6.0
    divsd %xmm13, %xmm8
    mulsd %xmm0, %xmm8
    
    # Term 2: w2 * (-s1 + 5*s2 + 2*s3)/6
    movsd %xmm4, %xmm12
    mov $0x8000000000000000, %rax
    movq %rax, %xmm13
    xorpd %xmm13, %xmm12     # -s1
    movsd %xmm5, %xmm13
    addsd %xmm13, %xmm13
    addsd %xmm13, %xmm13
    addsd %xmm13, %xmm13
    addsd %xmm13, %xmm13
    addsd %xmm13, %xmm13
    addsd %xmm5, %xmm13      # 5*s2
    addsd %xmm13, %xmm12
    movsd %xmm6, %xmm13
    addsd %xmm13, %xmm13     # 2*s3
    addsd %xmm13, %xmm12
    mov $0x4018000000000000, %rax
    movq %rax, %xmm13
    divsd %xmm13, %xmm12
    mulsd %xmm1, %xmm12
    addsd %xmm12, %xmm8
    
    # Term 3: w3 * (2*s2 + 5*s3 - s4)/6
    movsd %xmm5, %xmm12
    addsd %xmm12, %xmm12     # 2*s2
    movsd %xmm6, %xmm13
    addsd %xmm13, %xmm13
    addsd %xmm13, %xmm13
    addsd %xmm13, %xmm13
    addsd %xmm13, %xmm13
    addsd %xmm13, %xmm13
    addsd %xmm6, %xmm13      # 5*s3
    addsd %xmm13, %xmm12
    subsd %xmm7, %xmm12
    mov $0x4018000000000000, %rax
    movq %rax, %xmm13
    divsd %xmm13, %xmm12
    mulsd %xmm2, %xmm12
    addsd %xmm12, %xmm8
    
    movsd %xmm8, -88(%rbp)   # r_right
    
    # Left face: d = (0.3, 0.6, 0.1)
    mov $0x3fd3333333333333, %rax
    movq %rax, %xmm8         # 0.3
    movsd -64(%rbp), %xmm0
    mulsd %xmm8, %xmm0       # a1 = 0.3 * c1
    
    mov $0x3fe3333333333333, %rax
    movq %rax, %xmm9         # 0.6
    movsd -72(%rbp), %xmm1
    mulsd %xmm9, %xmm1       # a2 = 0.6 * c2
    
    mov $0x3fb999999999999a, %rax
    movq %rax, %xmm10        # 0.1
    movsd -80(%rbp), %xmm2
    mulsd %xmm10, %xmm2      # a3 = 0.1 * c3
    
    # Sum for normalization
    movsd %xmm0, %xmm11
    addsd %xmm1, %xmm11
    addsd %xmm2, %xmm11
    
    # w1 = a1 / sum, w2 = a2 / sum, w3 = a3 / sum
    movsd %xmm0, %xmm0
    divsd %xmm11, %xmm0
    movsd %xmm1, %xmm1
    divsd %xmm11, %xmm1
    movsd %xmm2, %xmm2
    divsd %xmm11, %xmm2
    
    # Left stencil: l = w1 * (-s0 + 5*s1 + 2*s2)/6 + w2 * (2*s1 + 5*s2 - s3)/6 + w3 * (11*s2 - 7*s3 + 2*s4)/6
    # Term 1: w1 * (-s0 + 5*s1 + 2*s2)/6
    movsd %xmm3, %xmm8
    mov $0x8000000000000000, %rax
    movq %rax, %xmm12
    xorpd %xmm12, %xmm8      # -s0
    movsd %xmm4, %xmm12
    addsd %xmm12, %xmm12
    addsd %xmm12, %xmm12
    addsd %xmm12, %xmm12
    addsd %xmm12, %xmm12
    addsd %xmm12, %xmm12
    addsd %xmm4, %xmm12      # 5*s1
    addsd %xmm12, %xmm8
    movsd %xmm5, %xmm12
    addsd %xmm12, %xmm12     # 2*s2
    addsd %xmm12, %xmm8
    mov $0x4018000000000000, %rax
    movq %rax, %xmm12
    divsd %xmm12, %xmm8
    mulsd %xmm0, %xmm8
    
    # Term 2: w2 * (2*s1 + 5*s2 - s3)/6
    movsd %xmm4, %xmm12
    addsd %xmm12, %xmm12     # 2*s1
    movsd %xmm5, %xmm13
    addsd %xmm13, %xmm13
    addsd %xmm13, %xmm13
    addsd %xmm13, %xmm13
    addsd %xmm13, %xmm13
    addsd %xmm13, %xmm13
    addsd %xmm5, %xmm13      # 5*s2
    addsd %xmm13, %xmm12
    subsd %xmm6, %xmm12
    mov $0x4018000000000000, %rax
    movq %rax, %xmm13
    divsd %xmm13, %xmm12
    mulsd %xmm1, %xmm12
    addsd %xmm12, %xmm8
    
    # Term 3: w3 * (11*s2 - 7*s3 + 2*s4)/6
    movsd %xmm5, %xmm12
    addsd %xmm12, %xmm12
    addsd %xmm12, %xmm12
    addsd %xmm12, %xmm12
    addsd %xmm12, %xmm12
    addsd %xmm12, %xmm12
    addsd %xmm12, %xmm12
    addsd %xmm12, %xmm12
    addsd %xmm12, %xmm12
    addsd %xmm12, %xmm12
    addsd %xmm5, %xmm12      # 11*s2
    movsd %xmm6, %xmm13
    addsd %xmm13, %xmm13
    addsd %xmm13, %xmm13
    addsd %xmm13, %xmm13
    addsd %xmm13, %xmm13
    addsd %xmm13, %xmm13
    addsd %xmm13, %xmm13
    addsd %xmm13, %xmm13
    subsd %xmm13, %xmm12     # 11*s2 - 7*s3
    movsd %xmm7, %xmm13
    addsd %xmm13, %xmm13     # 2*s4
    addsd %xmm13, %xmm12
    mov $0x4018000000000000, %rax
    movq %rax, %xmm13
    divsd %xmm13, %xmm12
    mulsd %xmm2, %xmm12
    addsd %xmm12, %xmm8
    
    movsd %xmm8, -96(%rbp)   # l_left
    
    # Apply flatness: r = f*r + (1-f)*s2, l = f*l + (1-f)*s2
    movsd -88(%rbp), %xmm0   # r
    movsd -96(%rbp), %xmm1   # l
    movsd %xmm5, %xmm2       # s2
    
    mov $0x3ff0000000000000, %rax
    movq %rax, %xmm3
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
    movsd %xmm2, %xmm5
    subsd %xmm1, %xmm5       # s2 - l
    mulsd %xmm5, %xmm4       # (r - s2) * (s2 - l)
    
    xorpd %xmm5, %xmm5
    comisd %xmm5, %xmm4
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
    add $256, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
