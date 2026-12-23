.text
.globl spark_weno

spark_weno:
    # System V AMD64 ABI: rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres, rcx=qm, r8=qp
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $416, %rsp
    
    # Save arguments
    mov %rdi, %r12           # n
    mov %rsi, %r13           # q
    mov %rdx, %r14           # flat
    mov %rcx, %r15           # qm
    mov %r8, %rbx            # qp
    movsd %xmm0, -56(%rbp)    # smalldens
    movsd %xmm1, -64(%rbp)   # smallpres
    
    # Load constants into memory for efficiency
    movsd .LC1(%rip), %xmm0
    movsd %xmm0, -72(%rbp)   # 1.0
    movsd .LC13_12(%rip), %xmm0
    movsd %xmm0, -80(%rbp)   # 13/12
    movsd .LC1_4(%rip), %xmm0
    movsd %xmm0, -88(%rbp)   # 1/4
    movsd .LC1e36(%rip), %xmm0
    movsd %xmm0, -96(%rbp)   # 1e-36
    
    xor %r10d, %r10d         # i = 0
.Li_loop:
    cmp %r12d, %r10d
    jge .Li_end
    
    # Get flat[i]
    mov %r10, %rax
    shl $3, %rax
    movsd (%r14,%rax), %xmm2 # f = flat[i]
    
    xor %r11d, %r11d         # v = 0
.Lv_loop:
    cmp $7, %r11d
    jge .Lv_end
    
    # Load stencil: s0,s1,s2,s3,s4 from cells i-2 to i+2
    mov %r10, %rax
    imul $7, %rax
    add %r11, %rax           # base offset 7*i+v
    
    movsd (%r13,%rax,8), %xmm3     # s0
    movsd 56(%r13,%rax,8), %xmm4   # s1 (7*8 bytes away)
    movsd 112(%r13,%rax,8), %xmm5  # s2
    movsd 168(%r13,%rax,8), %xmm6  # s3
    movsd 224(%r13,%rax,8), %xmm7  # s4
    
    movsd %xmm3, -104(%rbp)   # s0
    movsd %xmm4, -112(%rbp)   # s1
    movsd %xmm5, -120(%rbp)   # s2
    movsd %xmm6, -128(%rbp)   # s3
    movsd %xmm7, -136(%rbp)   # s4
    
    # Compute b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
    movsd -104(%rbp), %xmm3
    movsd -112(%rbp), %xmm4
    movsd -120(%rbp), %xmm5
    
    movsd %xmm3, %xmm8
    addsd %xmm4, %xmm4
    subsd %xmm4, %xmm8
    addsd %xmm5, %xmm8
    mulsd %xmm8, %xmm8
    movsd -80(%rbp), %xmm9
    mulsd %xmm9, %xmm8
    
    movsd -104(%rbp), %xmm3
    movsd -112(%rbp), %xmm4
    movsd -120(%rbp), %xmm5
    movsd %xmm3, %xmm9
    movsd .LC4(%rip), %xmm10
    movsd %xmm4, %xmm11
    mulsd %xmm10, %xmm11
    subsd %xmm11, %xmm9
    movsd .LC3(%rip), %xmm10
    movsd %xmm5, %xmm11
    mulsd %xmm10, %xmm11
    addsd %xmm11, %xmm9
    mulsd %xmm9, %xmm9
    movsd -88(%rbp), %xmm10
    mulsd %xmm10, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm8, -144(%rbp)   # b1
    
    # Compute b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
    movsd -112(%rbp), %xmm3
    movsd -120(%rbp), %xmm4
    movsd -128(%rbp), %xmm5
    
    movsd %xmm3, %xmm8
    addsd %xmm4, %xmm4
    subsd %xmm4, %xmm8
    addsd %xmm5, %xmm8
    mulsd %xmm8, %xmm8
    movsd -80(%rbp), %xmm9
    mulsd %xmm9, %xmm8
    
    movsd -112(%rbp), %xmm3
    movsd -128(%rbp), %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm3, %xmm3
    movsd -88(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm8
    movsd %xmm8, -152(%rbp)  # b2
    
    # Compute b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
    movsd -120(%rbp), %xmm3
    movsd -128(%rbp), %xmm4
    movsd -136(%rbp), %xmm5
    
    movsd %xmm3, %xmm8
    addsd %xmm4, %xmm4
    subsd %xmm4, %xmm8
    addsd %xmm5, %xmm8
    mulsd %xmm8, %xmm8
    movsd -80(%rbp), %xmm9
    mulsd %xmm9, %xmm8
    
    movsd .LC3(%rip), %xmm3
    movsd -120(%rbp), %xmm9
    mulsd %xmm3, %xmm9
    movsd .LC4(%rip), %xmm3
    movsd -128(%rbp), %xmm10
    mulsd %xmm3, %xmm10
    subsd %xmm10, %xmm9
    addsd -136(%rbp), %xmm9
    mulsd %xmm9, %xmm9
    movsd -88(%rbp), %xmm3
    mulsd %xmm3, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm8, -160(%rbp)  # b3
    
    # tau = |b1 - b3|
    movsd -144(%rbp), %xmm3
    movsd -160(%rbp), %xmm4
    subsd %xmm4, %xmm3
    movsd .LCabs_mask(%rip), %xmm4
    andpd %xmm4, %xmm3
    movsd %xmm3, -168(%rbp)  # tau
    
    # Compute c1, c2, c3
    movsd -144(%rbp), %xmm3
    movsd -152(%rbp), %xmm4
    movsd -160(%rbp), %xmm5
    movsd -96(%rbp), %xmm7
    movsd -72(%rbp), %xmm8
    movsd -168(%rbp), %xmm9
    
    addsd %xmm7, %xmm3
    movsd %xmm9, %xmm10
    divsd %xmm3, %xmm10
    addsd %xmm8, %xmm10
    movsd %xmm10, -176(%rbp)  # c1
    
    addsd %xmm7, %xmm4
    movsd %xmm9, %xmm10
    divsd %xmm4, %xmm10
    addsd %xmm8, %xmm10
    movsd %xmm10, -184(%rbp)  # c2
    
    addsd %xmm7, %xmm5
    movsd %xmm9, %xmm10
    divsd %xmm5, %xmm10
    addsd %xmm8, %xmm10
    movsd %xmm10, -192(%rbp)  # c3
    
    # Right face: d = (0.1, 0.6, 0.3)
    movsd .LC0_1(%rip), %xmm3
    movsd .LC0_6(%rip), %xmm4
    movsd .LC0_3(%rip), %xmm5
    movsd -176(%rbp), %xmm6
    movsd -184(%rbp), %xmm7
    movsd -192(%rbp), %xmm8
    
    movsd %xmm3, %xmm9
    mulsd %xmm6, %xmm9
    movsd %xmm9, -200(%rbp)  # a1_r
    
    movsd %xmm4, %xmm9
    mulsd %xmm7, %xmm9
    movsd %xmm9, -208(%rbp)  # a2_r
    
    movsd %xmm5, %xmm9
    mulsd %xmm8, %xmm9
    movsd %xmm9, -216(%rbp)  # a3_r
    
    movsd -200(%rbp), %xmm3
    addsd -208(%rbp), %xmm3
    addsd -216(%rbp), %xmm3
    movsd %xmm3, -224(%rbp)  # sum_a_r
    
    # Weights for right
    movsd -200(%rbp), %xmm3
    divsd -224(%rbp), %xmm3
    movsd %xmm3, -232(%rbp)  # w1_r
    movsd -208(%rbp), %xmm3
    divsd -224(%rbp), %xmm3
    movsd %xmm3, -240(%rbp)  # w2_r
    movsd -216(%rbp), %xmm3
    divsd -224(%rbp), %xmm3
    movsd %xmm3, -248(%rbp)  # w3_r
    
    # Right face interpolation
    movsd -104(%rbp), %xmm3
    movsd -112(%rbp), %xmm4
    movsd -120(%rbp), %xmm5
    movsd -128(%rbp), %xmm6
    movsd -136(%rbp), %xmm7
    
    movsd %xmm3, %xmm8
    addsd %xmm8, %xmm8
    movsd .LC7(%rip), %xmm9
    movsd %xmm4, %xmm10
    mulsd %xmm9, %xmm10
    subsd %xmm10, %xmm8
    movsd .LC11(%rip), %xmm9
    movsd %xmm5, %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm10, %xmm8
    movsd .LC1_6(%rip), %xmm9
    mulsd %xmm9, %xmm8
    movsd -232(%rbp), %xmm9
    mulsd %xmm9, %xmm8
    movsd %xmm8, -256(%rbp)  # term1_r
    
    movsd %xmm4, %xmm8
    xorpd %xmm9, %xmm9
    subsd %xmm8, %xmm9
    movsd .LC5(%rip), %xmm8
    movsd %xmm5, %xmm10
    mulsd %xmm8, %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm6, %xmm8
    addsd %xmm8, %xmm8
    addsd %xmm8, %xmm9
    movsd .LC1_6(%rip), %xmm8
    mulsd %xmm8, %xmm9
    movsd -240(%rbp), %xmm8
    mulsd %xmm8, %xmm9
    movsd %xmm9, -264(%rbp)  # term2_r
    
    movsd %xmm5, %xmm8
    addsd %xmm8, %xmm8
    movsd .LC5(%rip), %xmm9
    movsd %xmm6, %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm10, %xmm8
    subsd %xmm7, %xmm8
    movsd .LC1_6(%rip), %xmm9
    mulsd %xmm9, %xmm8
    movsd -248(%rbp), %xmm9
    mulsd %xmm9, %xmm8
    movsd %xmm8, -272(%rbp)  # term3_r
    
    movsd -256(%rbp), %xmm8
    addsd -264(%rbp), %xmm8
    addsd -272(%rbp), %xmm8
    movsd %xmm8, -280(%rbp)  # r
    
    # Apply flattening: r = f*r + (1-f)*s2
    movsd %xmm2, %xmm3
    movsd -280(%rbp), %xmm4
    mulsd %xmm3, %xmm4
    movsd -72(%rbp), %xmm5
    subsd %xmm3, %xmm5
    movsd -120(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm4
    movsd %xmm4, -280(%rbp)  # r_flat
    
    # Left face: d = (0.3, 0.6, 0.1)
    movsd .LC0_3(%rip), %xmm3
    movsd .LC0_6(%rip), %xmm4
    movsd .LC0_1(%rip), %xmm5
    movsd -176(%rbp), %xmm6
    movsd -184(%rbp), %xmm7
    movsd -192(%rbp), %xmm8
    
    movsd %xmm3, %xmm9
    mulsd %xmm6, %xmm9
    movsd %xmm9, -200(%rbp)  # a1_l
    
    movsd %xmm4, %xmm9
    mulsd %xmm7, %xmm9
    movsd %xmm9, -208(%rbp)  # a2_l
    
    movsd %xmm5, %xmm9
    mulsd %xmm8, %xmm9
    movsd %xmm9, -216(%rbp)  # a3_l
    
    movsd -200(%rbp), %xmm3
    addsd -208(%rbp), %xmm3
    addsd -216(%rbp), %xmm3
    movsd %xmm3, -224(%rbp)  # sum_a_l
    
    # Weights for left
    movsd -200(%rbp), %xmm3
    divsd -224(%rbp), %xmm3
    movsd %xmm3, -232(%rbp)  # w1_l
    movsd -208(%rbp), %xmm3
    divsd -224(%rbp), %xmm3
    movsd %xmm3, -240(%rbp)  # w2_l
    movsd -216(%rbp), %xmm3
    divsd -224(%rbp), %xmm3
    movsd %xmm3, -248(%rbp)  # w3_l
    
    # Left face interpolation
    movsd -104(%rbp), %xmm3
    movsd -112(%rbp), %xmm4
    movsd -120(%rbp), %xmm5
    movsd -128(%rbp), %xmm6
    movsd -136(%rbp), %xmm7
    
    xorpd %xmm8, %xmm8
    subsd %xmm3, %xmm8
    movsd .LC5(%rip), %xmm3
    movsd %xmm4, %xmm9
    mulsd %xmm3, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm5, %xmm3
    addsd %xmm3, %xmm3
    addsd %xmm3, %xmm8
    movsd .LC1_6(%rip), %xmm3
    mulsd %xmm3, %xmm8
    movsd -232(%rbp), %xmm3
    mulsd %xmm3, %xmm8
    movsd %xmm8, -256(%rbp)  # term1_l
    
    movsd %xmm4, %xmm8
    addsd %xmm8, %xmm8
    movsd .LC5(%rip), %xmm3
    movsd %xmm5, %xmm9
    mulsd %xmm3, %xmm9
    addsd %xmm9, %xmm8
    subsd %xmm6, %xmm8
    movsd .LC1_6(%rip), %xmm3
    mulsd %xmm3, %xmm8
    movsd -240(%rbp), %xmm3
    mulsd %xmm3, %xmm8
    movsd %xmm8, -264(%rbp)  # term2_l
    
    movsd .LC11(%rip), %xmm3
    movsd %xmm5, %xmm8
    mulsd %xmm3, %xmm8
    movsd .LC7(%rip), %xmm3
    movsd %xmm6, %xmm9
    mulsd %xmm3, %xmm9
    subsd %xmm9, %xmm8
    movsd %xmm7, %xmm3
    addsd %xmm3, %xmm3
    addsd %xmm3, %xmm8
    movsd .LC1_6(%rip), %xmm3
    mulsd %xmm3, %xmm8
    movsd -248(%rbp), %xmm3
    mulsd %xmm3, %xmm8
    movsd %xmm8, -272(%rbp)  # term3_l
    
    movsd -256(%rbp), %xmm8
    addsd -264(%rbp), %xmm8
    addsd -272(%rbp), %xmm8
    movsd %xmm8, -288(%rbp)  # l
    
    # Apply flattening: l = f*l + (1-f)*s2
    movsd %xmm2, %xmm3
    movsd -288(%rbp), %xmm4
    mulsd %xmm3, %xmm4
    movsd -72(%rbp), %xmm5
    subsd %xmm3, %xmm5
    movsd -120(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm4
    movsd %xmm4, -288(%rbp)  # l_flat
    
    # Check monotonicity: if (r-s2)*(s2-l) <= 0, set r=l=s2
    movsd -280(%rbp), %xmm3
    movsd -120(%rbp), %xmm4
    movsd -288(%rbp), %xmm5
    
    movsd %xmm3, %xmm6
    subsd %xmm4, %xmm6
    movsd %xmm4, %xmm7
    subsd %xmm5, %xmm7
    mulsd %xmm7, %xmm6
    
    xorpd %xmm7, %xmm7
    ucomisd %xmm7, %xmm6
    ja .Lno_limit
    movsd %xmm4, %xmm3
    movsd %xmm3, -280(%rbp)
    movsd %xmm3, -288(%rbp)
    
.Lno_limit:
    # Store results
    mov %r10, %rax
    imul $7, %rax
    add %r11, %rax
    
    movsd -280(%rbp), %xmm3
    movsd %xmm3, (%rbx,%rax,8)
    movsd -288(%rbp), %xmm3
    movsd %xmm3, (%r15,%rax,8)
    
    inc %r11d
    jmp .Lv_loop
    
.Lv_end:
    # Enforce minimums
    mov %r10, %rax
    imul $7, %rax
    
    movsd (%rbx,%rax,8), %xmm3
    movsd -56(%rbp), %xmm4
    maxsd %xmm4, %xmm3
    movsd %xmm3, (%rbx,%rax,8)
    
    movsd (%r15,%rax,8), %xmm3
    maxsd %xmm4, %xmm3
    movsd %xmm3, (%r15,%rax,8)
    
    add $32, %rax
    movsd (%rbx,%rax,8), %xmm3
    movsd -64(%rbp), %xmm4
    maxsd %xmm4, %xmm3
    movsd %xmm3, (%rbx,%rax,8)
    
    movsd (%r15,%rax,8), %xmm3
    maxsd %xmm4, %xmm3
    movsd %xmm3, (%r15,%rax,8)
    
    inc %r10d
    jmp .Li_loop
    
.Li_end:
    add $416, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.LC1: .double 1.0
.LC3: .double 3.0
.LC4: .double 4.0
.LC5: .double 5.0
.LC7: .double 7.0
.LC11: .double 11.0
.LC0_1: .double 0.1
.LC0_3: .double 0.3
.LC0_6: .double 0.6
.LC1_4: .double 0.25
.LC1_6: .double 0.16666666666666667
.LC13_12: .double 1.08333333333333333
.LC1e36: .double 1e-36
.LCabs_mask: .quad 0x7fffffffffffffff
