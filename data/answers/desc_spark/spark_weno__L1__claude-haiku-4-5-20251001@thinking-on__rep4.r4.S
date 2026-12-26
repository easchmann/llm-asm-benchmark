.section .rodata
.LC1: .double 1.0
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

.text
.globl spark_weno

spark_weno:
    # Arguments: rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres, rcx=qm, r8=qp
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $304, %rsp
    
    # Save arguments
    mov %rdi, %r12           # n
    mov %rsi, %r13           # q
    mov %rdx, %r14           # flat
    mov %rcx, %r15           # qm
    mov %r8, %rbx            # qp
    movsd %xmm0, -56(%rbp)   # smalldens
    movsd %xmm1, -64(%rbp)   # smallpres
    
    # Constants
    movsd .LC13_12(%rip), %xmm0
    movsd %xmm0, -72(%rbp)   # 13/12
    movsd .LC1_4(%rip), %xmm0
    movsd %xmm0, -80(%rbp)   # 1/4
    movsd .LC1e36(%rip), %xmm0
    movsd %xmm0, -88(%rbp)   # 1e-36
    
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
    mov %r11, %rcx
    imul $7, %rax
    add %rcx, %rax           # rax = 7*i+v (as index, use with scale 8)
    
    movsd (%r13,%rax,8), %xmm3     # s0
    movsd 56(%r13,%rax,8), %xmm4   # s1 (offset: 7*8)
    movsd 112(%r13,%rax,8), %xmm5  # s2 (offset: 14*8)
    movsd 168(%r13,%rax,8), %xmm6  # s3 (offset: 21*8)
    movsd 224(%r13,%rax,8), %xmm7  # s4 (offset: 28*8)
    
    movsd %xmm3, -96(%rbp)   # s0
    movsd %xmm4, -104(%rbp)  # s1
    movsd %xmm5, -112(%rbp)  # s2
    movsd %xmm6, -120(%rbp)  # s3
    movsd %xmm7, -128(%rbp)  # s4
    
    # Compute b1, b2, b3
    # b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
    movsd -96(%rbp), %xmm3
    movsd -104(%rbp), %xmm4
    movsd -112(%rbp), %xmm5
    
    movsd %xmm3, %xmm8
    subsd %xmm4, %xmm8
    subsd %xmm4, %xmm8
    addsd %xmm5, %xmm8
    mulsd %xmm8, %xmm8      # (s0-2*s1+s2)^2
    movsd -72(%rbp), %xmm9
    mulsd %xmm9, %xmm8
    
    movsd %xmm3, %xmm9
    movsd %xmm4, %xmm10
    movsd %xmm5, %xmm11
    subsd %xmm10, %xmm9
    subsd %xmm10, %xmm9
    subsd %xmm10, %xmm9
    subsd %xmm10, %xmm9
    addsd %xmm11, %xmm9
    addsd %xmm11, %xmm9
    addsd %xmm11, %xmm9
    mulsd %xmm9, %xmm9      # (s0-4*s1+3*s2)^2
    movsd -80(%rbp), %xmm10
    mulsd %xmm10, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm8, -136(%rbp)  # b1
    
    # b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
    movsd -104(%rbp), %xmm3
    movsd -112(%rbp), %xmm4
    movsd -120(%rbp), %xmm5
    
    movsd %xmm3, %xmm8
    subsd %xmm4, %xmm8
    subsd %xmm4, %xmm8
    addsd %xmm5, %xmm8
    mulsd %xmm8, %xmm8
    movsd -72(%rbp), %xmm9
    mulsd %xmm9, %xmm8
    
    movsd -104(%rbp), %xmm3
    movsd -120(%rbp), %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm3, %xmm3
    movsd -80(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm8
    movsd %xmm8, -144(%rbp)  # b2
    
    # b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
    movsd -112(%rbp), %xmm3
    movsd -120(%rbp), %xmm4
    movsd -128(%rbp), %xmm5
    
    movsd %xmm3, %xmm8
    subsd %xmm4, %xmm8
    subsd %xmm4, %xmm8
    addsd %xmm5, %xmm8
    mulsd %xmm8, %xmm8
    movsd -72(%rbp), %xmm9
    mulsd %xmm9, %xmm8
    
    movsd -112(%rbp), %xmm9    # s2
    addsd -112(%rbp), %xmm9    # 2*s2
    addsd -112(%rbp), %xmm9    # 3*s2
    movsd -120(%rbp), %xmm10   # s3
    subsd %xmm10, %xmm9        # 3*s2 - s3
    subsd %xmm10, %xmm9        # 3*s2 - 2*s3
    subsd %xmm10, %xmm9        # 3*s2 - 3*s3
    subsd %xmm10, %xmm9        # 3*s2 - 4*s3
    addsd -128(%rbp), %xmm9    # 3*s2 - 4*s3 + s4
    mulsd %xmm9, %xmm9         # (3*s2 - 4*s3 + s4)^2
    movsd -80(%rbp), %xmm10
    mulsd %xmm10, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm8, -152(%rbp)  # b3
    
    # tau = |b1 - b3|
    movsd -136(%rbp), %xmm3
    movsd -152(%rbp), %xmm4
    subsd %xmm4, %xmm3
    movsd .LCabs_mask(%rip), %xmm4
    andpd %xmm4, %xmm3
    movsd %xmm3, -160(%rbp)  # tau
    
    # Compute c1, c2, c3
    movsd -136(%rbp), %xmm3
    movsd -144(%rbp), %xmm4
    movsd -152(%rbp), %xmm5
    movsd -88(%rbp), %xmm7
    movsd -160(%rbp), %xmm9
    
    addsd %xmm7, %xmm3
    movsd %xmm9, %xmm10
    divsd %xmm3, %xmm10
    movsd .LC1(%rip), %xmm8
    addsd %xmm8, %xmm10
    movsd %xmm10, -168(%rbp)  # c1
    
    addsd %xmm7, %xmm4
    movsd %xmm9, %xmm10
    divsd %xmm4, %xmm10
    addsd %xmm8, %xmm10
    movsd %xmm10, -176(%rbp)  # c2
    
    addsd %xmm7, %xmm5
    movsd %xmm9, %xmm10
    divsd %xmm5, %xmm10
    addsd %xmm8, %xmm10
    movsd %xmm10, -184(%rbp)  # c3
    
    # Right face weights: d = (0.1, 0.6, 0.3)
    movsd .LC0_1(%rip), %xmm3
    movsd .LC0_6(%rip), %xmm4
    movsd .LC0_3(%rip), %xmm5
    movsd -168(%rbp), %xmm6
    movsd -176(%rbp), %xmm7
    movsd -184(%rbp), %xmm8
    
    mulsd %xmm6, %xmm3
    mulsd %xmm7, %xmm4
    mulsd %xmm8, %xmm5
    
    movsd %xmm3, -192(%rbp)   # a1
    movsd %xmm4, -200(%rbp)   # a2
    movsd %xmm5, -208(%rbp)   # a3
    
    addsd %xmm3, %xmm4
    addsd %xmm5, %xmm4
    movsd %xmm4, -216(%rbp)   # sum
    
    movsd -192(%rbp), %xmm3
    divsd -216(%rbp), %xmm3
    movsd %xmm3, -224(%rbp)   # w1
    
    movsd -200(%rbp), %xmm3
    divsd -216(%rbp), %xmm3
    movsd %xmm3, -232(%rbp)   # w2
    
    movsd -208(%rbp), %xmm3
    divsd -216(%rbp), %xmm3
    movsd %xmm3, -240(%rbp)   # w3
    
    # Right interpolation: w1*(2*s0-7*s1+11*s2)/6 + w2*(-s1+5*s2+2*s3)/6 + w3*(2*s2+5*s3-s4)/6
    movsd -96(%rbp), %xmm3
    movsd -104(%rbp), %xmm4
    movsd -112(%rbp), %xmm5
    movsd -120(%rbp), %xmm6
    movsd -128(%rbp), %xmm7
    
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
    movsd -224(%rbp), %xmm9
    mulsd %xmm9, %xmm8
    movsd %xmm8, -248(%rbp)   # term1
    
    xorpd %xmm8, %xmm8
    subsd %xmm4, %xmm8
    movsd .LC5(%rip), %xmm4
    movsd %xmm5, %xmm9
    mulsd %xmm4, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm6, %xmm9
    addsd %xmm9, %xmm9
    addsd %xmm9, %xmm8
    movsd .LC1_6(%rip), %xmm9
    mulsd %xmm9, %xmm8
    movsd -232(%rbp), %xmm9
    mulsd %xmm9, %xmm8
    movsd %xmm8, -256(%rbp)   # term2
    
    movsd %xmm5, %xmm8
    addsd %xmm8, %xmm8
    movsd .LC5(%rip), %xmm9
    movsd %xmm6, %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm10, %xmm8
    subsd %xmm7, %xmm8
    movsd .LC1_6(%rip), %xmm9
    mulsd %xmm9, %xmm8
    movsd -240(%rbp), %xmm9
    mulsd %xmm9, %xmm8
    movsd %xmm8, -264(%rbp)   # term3
    
    movsd -248(%rbp), %xmm8
    addsd -256(%rbp), %xmm8
    addsd -264(%rbp), %xmm8
    movsd %xmm8, -272(%rbp)   # r
    
    # Flatten: r = f*r + (1-f)*s2
    movsd %xmm2, %xmm3
    movsd -272(%rbp), %xmm4
    mulsd %xmm3, %xmm4
    movsd .LC1(%rip), %xmm5
    subsd %xmm3, %xmm5
    movsd -112(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm4
    movsd %xmm4, -272(%rbp)   # r_flat
    
    # Left face weights: d = (0.3, 0.6, 0.1)
    movsd .LC0_3(%rip), %xmm3
    movsd .LC0_6(%rip), %xmm4
    movsd .LC0_1(%rip), %xmm5
    movsd -168(%rbp), %xmm6
    movsd -176(%rbp), %xmm7
    movsd -184(%rbp), %xmm8
    
    mulsd %xmm6, %xmm3
    mulsd %xmm7, %xmm4
    mulsd %xmm8, %xmm5
    
    movsd %xmm3, -192(%rbp)
    movsd %xmm4, -200(%rbp)
    movsd %xmm5, -208(%rbp)
    
    addsd %xmm3, %xmm4
    addsd %xmm5, %xmm4
    movsd %xmm4, -216(%rbp)
    
    movsd -192(%rbp), %xmm3
    divsd -216(%rbp), %xmm3
    movsd %xmm3, -224(%rbp)
    
    movsd -200(%rbp), %xmm3
    divsd -216(%rbp), %xmm3
    movsd %xmm3, -232(%rbp)
    
    movsd -208(%rbp), %xmm3
    divsd -216(%rbp), %xmm3
    movsd %xmm3, -240(%rbp)
    
    # Left interpolation: w1*(-s0+5*s1+2*s2)/6 + w2*(2*s1+5*s2-s3)/6 + w3*(11*s2-7*s3+2*s4)/6
    movsd -96(%rbp), %xmm3
    movsd -104(%rbp), %xmm4
    movsd -112(%rbp), %xmm5
    movsd -120(%rbp), %xmm6
    movsd -128(%rbp), %xmm7
    
    xorpd %xmm8, %xmm8
    subsd %xmm3, %xmm8
    movsd .LC5(%rip), %xmm3
    movsd %xmm4, %xmm9
    mulsd %xmm3, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm5, %xmm9
    addsd %xmm9, %xmm9
    addsd %xmm9, %xmm8
    movsd .LC1_6(%rip), %xmm9
    mulsd %xmm9, %xmm8
    movsd -224(%rbp), %xmm9
    mulsd %xmm9, %xmm8
    movsd %xmm8, -248(%rbp)
    
    movsd %xmm4, %xmm8
    addsd %xmm8, %xmm8
    movsd .LC5(%rip), %xmm3
    movsd %xmm5, %xmm9
    mulsd %xmm3, %xmm9
    addsd %xmm9, %xmm8
    subsd %xmm6, %xmm8
    movsd .LC1_6(%rip), %xmm3
    mulsd %xmm3, %xmm8
    movsd -232(%rbp), %xmm3
    mulsd %xmm3, %xmm8
    movsd %xmm8, -256(%rbp)
    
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
    movsd -240(%rbp), %xmm3
    mulsd %xmm3, %xmm8
    movsd %xmm8, -264(%rbp)
    
    movsd -248(%rbp), %xmm8
    addsd -256(%rbp), %xmm8
    addsd -264(%rbp), %xmm8
    movsd %xmm8, -280(%rbp)   # l
    
    # Flatten: l = f*l + (1-f)*s2
    movsd %xmm2, %xmm3
    movsd -280(%rbp), %xmm4
    mulsd %xmm3, %xmm4
    movsd .LC1(%rip), %xmm5
    subsd %xmm3, %xmm5
    movsd -112(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm4
    movsd %xmm4, -280(%rbp)   # l_flat
    
    # Monotonicity check: if (r-s2)*(s2-l) <= 0, set r=l=s2
    movsd -272(%rbp), %xmm3
    movsd -112(%rbp), %xmm4
    movsd -280(%rbp), %xmm5
    
    movsd %xmm3, %xmm6
    subsd %xmm4, %xmm6
    movsd %xmm4, %xmm7
    subsd %xmm5, %xmm7
    mulsd %xmm7, %xmm6
    
    xorpd %xmm7, %xmm7
    ucomisd %xmm7, %xmm6
    ja .Lno_limit
    movsd %xmm4, %xmm3
    movsd %xmm3, -272(%rbp)
    movsd %xmm3, -280(%rbp)
    
.Lno_limit:
    # Store results to qp and qm
    mov %r10, %rax
    mov %r11, %rcx
    imul $7, %rax
    add %rcx, %rax
    
    movsd -272(%rbp), %xmm3
    movsd %xmm3, (%rbx,%rax,8)    # qp[7*i+v]
    movsd -280(%rbp), %xmm3
    movsd %xmm3, (%r15,%rax,8)    # qm[7*i+v]
    
    inc %r11d
    jmp .Lv_loop
    
.Lv_end:
    # Enforce minimums for cell i
    mov %r10, %rax
    imul $7, %rax
    
    # density (variable 0)
    movsd (%rbx,%rax,8), %xmm3
    movsd -56(%rbp), %xmm4
    maxsd %xmm4, %xmm3
    movsd %xmm3, (%rbx,%rax,8)
    
    movsd (%r15,%rax,8), %xmm3
    maxsd %xmm4, %xmm3
    movsd %xmm3, (%r15,%rax,8)
    
    # pressure (variable 4)
    movsd 32(%rbx,%rax,8), %xmm3
    movsd -64(%rbp), %xmm4
    maxsd %xmm4, %xmm3
    movsd %xmm3, 32(%rbx,%rax,8)
    
    movsd 32(%r15,%rax,8), %xmm3
    maxsd %xmm4, %xmm3
    movsd %xmm3, 32(%r15,%rax,8)
    
    inc %r10d
    jmp .Li_loop
    
.Li_end:
    add $304, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
