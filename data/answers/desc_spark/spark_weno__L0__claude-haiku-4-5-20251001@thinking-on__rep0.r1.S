.globl spark_weno
spark_weno:
    push %rbp
    mov %rsp, %rbp
    sub $256, %rsp
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Store parameters
    mov %rdi, -8(%rbp)        # n
    mov %rsi, -16(%rbp)       # q
    mov %rdx, -24(%rbp)       # flat
    movsd %xmm0, -32(%rbp)    # smalldens
    movsd %xmm1, -40(%rbp)    # smallpres
    mov %rcx, -48(%rbp)       # qm
    mov %r8, -56(%rbp)        # qp
    
    xor %r15, %r15            # i = 0
    
.Li:
    cmp %rdi, %r15
    jge .Li_done
    
    # Load flatness factor flat[i]
    mov -24(%rbp), %r8
    movsd (%r8, %r15, 8), %xmm14
    
    # Compute 7*i for element index base
    mov %r15, %r9
    imul $7, %r9              # 7*i
    
    xor %r14, %r14            # v = 0
    
.Lv:
    cmp $7, %r14
    jge .Lv_done
    
    # Compute element index: 7*i + v
    mov %r9, %r10
    add %r14, %r10            # 7*i + v
    
    # Load stencil points s0..s4
    # Note: scale factor 8 for double array
    mov -16(%rbp), %r8
    movsd (%r8, %r10, 8), %xmm3       # s0 = q[7*i+v]
    movsd 56(%r8, %r10, 8), %xmm4    # s1 = q[7*(i+1)+v]
    movsd 112(%r8, %r10, 8), %xmm5   # s2 = q[7*(i+2)+v]
    movsd 168(%r8, %r10, 8), %xmm6   # s3 = q[7*(i+3)+v]
    movsd 224(%r8, %r10, 8), %xmm7   # s4 = q[7*(i+4)+v]
    
    movsd %xmm5, -64(%rbp)    # save s2
    
    # === Compute b1 ===
    movsd %xmm3, %xmm8        # s0
    movsd %xmm4, %xmm9        # s1
    mulsd .D2(%rip), %xmm9    # 2*s1
    subsd %xmm9, %xmm8        # s0 - 2*s1
    addsd %xmm5, %xmm8        # t = s0 - 2*s1 + s2
    
    movsd %xmm3, %xmm9        # s0
    movsd %xmm4, %xmm10       # s1
    mulsd .D4(%rip), %xmm10   # 4*s1
    subsd %xmm10, %xmm9       # s0 - 4*s1
    movsd %xmm5, %xmm10       # s2
    mulsd .D3(%rip), %xmm10   # 3*s2
    addsd %xmm10, %xmm9       # u = s0 - 4*s1 + 3*s2
    
    movsd %xmm8, %xmm10
    mulsd %xmm10, %xmm10      # t*t
    mulsd .D13_12(%rip), %xmm10
    movsd %xmm9, %xmm11
    mulsd %xmm11, %xmm11      # u*u
    mulsd .D1_4(%rip), %xmm11
    addsd %xmm11, %xmm10      # b1
    movsd %xmm10, -72(%rbp)
    
    # === Compute b2 ===
    movsd %xmm4, %xmm8        # s1
    movsd %xmm5, %xmm9        # s2
    mulsd .D2(%rip), %xmm9    # 2*s2
    subsd %xmm9, %xmm8        # s1 - 2*s2
    addsd %xmm6, %xmm8        # t = s1 - 2*s2 + s3
    
    movsd %xmm4, %xmm9        # s1
    subsd %xmm6, %xmm9        # u = s1 - s3
    
    movsd %xmm8, %xmm10
    mulsd %xmm10, %xmm10      # t*t
    mulsd .D13_12(%rip), %xmm10
    movsd %xmm9, %xmm11
    mulsd %xmm11, %xmm11      # u*u
    mulsd .D1_4(%rip), %xmm11
    addsd %xmm11, %xmm10      # b2
    movsd %xmm10, -80(%rbp)
    
    # === Compute b3 ===
    movsd %xmm5, %xmm8        # s2
    movsd %xmm6, %xmm9        # s3
    mulsd .D2(%rip), %xmm9    # 2*s3
    subsd %xmm9, %xmm8        # s2 - 2*s3
    addsd %xmm7, %xmm8        # t = s2 - 2*s3 + s4
    
    movsd %xmm5, %xmm9        # s2
    mulsd .D3(%rip), %xmm9    # 3*s2
    movsd %xmm6, %xmm10       # s3
    mulsd .D4(%rip), %xmm10   # 4*s3
    subsd %xmm10, %xmm9       # 3*s2 - 4*s3
    addsd %xmm7, %xmm9        # u = 3*s2 - 4*s3 + s4
    
    movsd %xmm8, %xmm10
    mulsd %xmm10, %xmm10      # t*t
    mulsd .D13_12(%rip), %xmm10
    movsd %xmm9, %xmm11
    mulsd %xmm11, %xmm11      # u*u
    mulsd .D1_4(%rip), %xmm11
    addsd %xmm11, %xmm10      # b3
    movsd %xmm10, -88(%rbp)
    
    # === Compute tau = |b1 - b3| ===
    movsd -72(%rbp), %xmm8    # b1
    subsd -88(%rbp), %xmm8    # b1 - b3
    xorpd %xmm9, %xmm9
    subsd %xmm8, %xmm9        # -tau
    maxsd %xmm9, %xmm8        # |tau|
    movsd %xmm8, -96(%rbp)
    
    # === Adjust b1, b2, b3 with tau ===
    movsd -72(%rbp), %xmm8    # b1
    addsd .D1e36(%rip), %xmm8 # b1 + 1e-36
    movsd -96(%rbp), %xmm9    # tau
    divsd %xmm8, %xmm9        # tau / (b1 + 1e-36)
    addsd .D1(%rip), %xmm9    # 1 + tau/(b1+1e-36)
    movsd %xmm9, -72(%rbp)
    
    movsd -80(%rbp), %xmm8    # b2
    addsd .D1e36(%rip), %xmm8 # b2 + 1e-36
    movsd -96(%rbp), %xmm9    # tau
    divsd %xmm8, %xmm9        # tau / (b2 + 1e-36)
    addsd .D1(%rip), %xmm9    # 1 + tau/(b2+1e-36)
    movsd %xmm9, -80(%rbp)
    
    movsd -88(%rbp), %xmm8    # b3
    addsd .D1e36(%rip), %xmm8 # b3 + 1e-36
    movsd -96(%rbp), %xmm9    # tau
    divsd %xmm8, %xmm9        # tau / (b3 + 1e-36)
    addsd .D1(%rip), %xmm9    # 1 + tau/(b3+1e-36)
    movsd %xmm9, -88(%rbp)
    
    # === Compute up (right biased) ===
    # a1 = 0.1*b1, a2 = 0.6*b2, a3 = 0.3*b3
    movsd -72(%rbp), %xmm8    # b1
    mulsd .D0_1(%rip), %xmm8  # 0.1*b1
    movsd -80(%rbp), %xmm9    # b2
    mulsd .D0_6(%rip), %xmm9  # 0.6*b2
    addsd %xmm9, %xmm8
    movsd -88(%rbp), %xmm9    # b3
    mulsd .D0_3(%rip), %xmm9  # 0.3*b3
    addsd %xmm9, %xmm8        # sum = 0.1*b1 + 0.6*b2 + 0.3*b3
    
    movsd .D1(%rip), %xmm9
    divsd %xmm8, %xmm9        # inv
    movsd %xmm9, -104(%rbp)
    
    # Stencil 1: 2/6*s0 - 7/6*s1 + 11/6*s2
    movsd %xmm3, %xmm8        # s0
    mulsd .D2_6(%rip), %xmm8
    movsd %xmm4, %xmm9        # s1
    mulsd .DN7_6(%rip), %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm5, %xmm9        # s2
    mulsd .D11_6(%rip), %xmm9
    addsd %xmm9, %xmm8
    mulsd .D0_1(%rip), %xmm8  # weight 0.1
    mulsd -72(%rbp), %xmm8    # weight b1
    movsd %xmm8, -112(%rbp)
    
    # Stencil 2: -1/6*s1 + 5/6*s2 + 2/6*s3
    movsd %xmm4, %xmm8        # s1
    mulsd .DN1_6(%rip), %xmm8
    movsd %xmm5, %xmm9        # s2
    mulsd .D5_6(%rip), %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm6, %xmm9        # s3
    mulsd .D2_6(%rip), %xmm9
    addsd %xmm9, %xmm8
    mulsd .D0_6(%rip), %xmm8  # weight 0.6
    mulsd -80(%rbp), %xmm8    # weight b2
    addsd -112(%rbp), %xmm8
    movsd %xmm8, -112(%rbp)
    
    # Stencil 3: 2/6*s2 + 5/6*s3 - 1/6*s4
    movsd %xmm5, %xmm8        # s2
    mulsd .D2_6(%rip), %xmm8
    movsd %xmm6, %xmm9        # s3
    mulsd .D5_6(%rip), %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm7, %xmm9        # s4
    mulsd .DN1_6(%rip), %xmm9
    addsd %xmm9, %xmm8
    mulsd .D0_3(%rip), %xmm8  # weight 0.3
    mulsd -88(%rbp), %xmm8    # weight b3
    addsd -112(%rbp), %xmm8
    
    mulsd -104(%rbp), %xmm8   # inv
    movsd %xmm8, -112(%rbp)
    
    # === Compute um (left biased) ===
    # a1 = 0.3*b1, a2 = 0.6*b2, a3 = 0.1*b3
    movsd -72(%rbp), %xmm8    # b1
    mulsd .D0_3(%rip), %xmm8  # 0.3*b1
    movsd -80(%rbp), %xmm9    # b2
    mulsd .D0_6(%rip), %xmm9  # 0.6*b2
    addsd %xmm9, %xmm8
    movsd -88(%rbp), %xmm9    # b3
    mulsd .D0_1(%rip), %xmm9  # 0.1*b3
    addsd %xmm9, %xmm8
    
    movsd .D1(%rip), %xmm9
    divsd %xmm8, %xmm9        # inv
    movsd %xmm9, -104(%rbp)
    
    # Stencil 1: -1/6*s0 + 5/6*s1 + 2/6*s2
    movsd %xmm3, %xmm8        # s0
    mulsd .DN1_6(%rip), %xmm8
    movsd %xmm4, %xmm9        # s1
    mulsd .D5_6(%rip), %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm5, %xmm9        # s2
    mulsd .D2_6(%rip), %xmm9
    addsd %xmm9, %xmm8
    mulsd .D0_3(%rip), %xmm8  # weight 0.3
    mulsd -72(%rbp), %xmm8    # weight b1
    movsd %xmm8, -120(%rbp)
    
    # Stencil 2: 2/6*s1 + 5/6*s2 - 1/6*s3
    movsd %xmm4, %xmm8        # s1
    mulsd .D2_6(%rip), %xmm8
    movsd %xmm5, %xmm9        # s2
    mulsd .D5_6(%rip), %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm6, %xmm9        # s3
    mulsd .DN1_6(%rip), %xmm9
    addsd %xmm9, %xmm8
    mulsd .D0_6(%rip), %xmm8  # weight 0.6
    mulsd -80(%rbp), %xmm8    # weight b2
    addsd -120(%rbp), %xmm8
    movsd %xmm8, -120(%rbp)
    
    # Stencil 3: 11/6*s2 - 7/6*s3 + 2/6*s4
    movsd %xmm5, %xmm8        # s2
    mulsd .D11_6(%rip), %xmm8
    movsd %xmm6, %xmm9        # s3
    mulsd .DN7_6(%rip), %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm7, %xmm9        # s4
    mulsd .D2_6(%rip), %xmm9
    addsd %xmm9, %xmm8
    mulsd .D0_1(%rip), %xmm8  # weight 0.1
    mulsd -88(%rbp), %xmm8    # weight b3
    addsd -120(%rbp), %xmm8
    
    mulsd -104(%rbp), %xmm8   # inv
    movsd %xmm8, -120(%rbp)
    
    # === Apply flatness ===
    movsd -112(%rbp), %xmm8   # up
    mulsd %xmm14, %xmm8       # f*up
    movsd .D1(%rip), %xmm9
    subsd %xmm14, %xmm9       # 1-f
    movsd -64(%rbp), %xmm10   # s2
    mulsd %xmm9, %xmm10       # (1-f)*s2
    addsd %xmm10, %xmm8
    movsd %xmm8, -112(%rbp)
    
    movsd -120(%rbp), %xmm8   # um
    mulsd %xmm14, %xmm8       # f*um
    movsd .D1(%rip), %xmm9
    subsd %xmm14, %xmm9       # 1-f
    movsd -64(%rbp), %xmm10   # s2
    mulsd %xmm9, %xmm10       # (1-f)*s2
    addsd %xmm10, %xmm8
    movsd %xmm8, -120(%rbp)
    
    # === Monotonicity check ===
    movsd -112(%rbp), %xmm8   # up
    subsd -64(%rbp), %xmm8    # up - s2
    movsd -64(%rbp), %xmm9    # s2
    subsd -120(%rbp), %xmm9   # s2 - um
    mulsd %xmm9, %xmm8        # (up-s2)*(s2-um)
    
    xorpd %xmm9, %xmm9
    comisd %xmm8, %xmm9
    jb .Lmono_ok
    
    # Not monotonic
    movsd -64(%rbp), %xmm8
    movsd %xmm8, -112(%rbp)
    movsd %xmm8, -120(%rbp)
    
.Lmono_ok:
    # Store results
    mov -56(%rbp), %r8        # qp
    mov -48(%rbp), %r10       # qm
    mov %r9, %r11
    add %r14, %r11            # 7*i + v
    
    movsd -112(%rbp), %xmm8
    movsd %xmm8, (%r8, %r11, 8)
    
    movsd -120(%rbp), %xmm8
    movsd %xmm8, (%r10, %r11, 8)
    
    inc %r14
    jmp .Lv
    
.Lv_done:
    # Apply minimum constraints on qp and qm
    mov %r9, %r11             # 7*i
    mov -56(%rbp), %r8        # qp
    mov -48(%rbp), %r10       # qm
    
    # qp[7*i+DENS] >= smalldens
    movsd (%r8, %r11, 8), %xmm8
    movsd -32(%rbp), %xmm9
    comisd %xmm8, %xmm9
    jbe .Lqp_d_ok
    movsd %xmm9, (%r8, %r11, 8)
.Lqp_d_ok:
    
    # qp[7*i+PRES] >= smallpres (PRES is at offset 4)
    mov %r11, %r12
    add $4, %r12
    movsd (%r8, %r12, 8), %xmm8
    movsd -40(%rbp), %xmm9
    comisd %xmm8, %xmm9
    jbe .Lqp_p_ok
    movsd %xmm9, (%r8, %r12, 8)
.Lqp_p_ok:
    
    # qm[7*i+DENS] >= smalldens
    movsd (%r10, %r11, 8), %xmm8
    movsd -32(%rbp), %xmm9
    comisd %xmm8, %xmm9
    jbe .Lqm_d_ok
    movsd %xmm9, (%r10, %r11, 8)
.Lqm_d_ok:
    
    # qm[7*i+PRES] >= smallpres (PRES is at offset 4)
    movsd (%r10, %r12, 8), %xmm8
    movsd -40(%rbp), %xmm9
    comisd %xmm8, %xmm9
    jbe .Lqm_p_ok
    movsd %xmm9, (%r10, %r12, 8)
.Lqm_p_ok:
    
    inc %r15
    jmp .Li
    
.Li_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret

.section .rodata
.align 8
.D1:        .double 1.0
.D2:        .double 2.0
.D3:        .double 3.0
.D4:        .double 4.0
.D0_1:      .double 0.1
.D0_3:      .double 0.3
.D0_6:      .double 0.6
.D1_4:      .double 0.25
.D1_6:      .double 0.16666666666667
.D2_6:      .double 0.33333333333333
.D5_6:      .double 0.83333333333333
.D7_6:      .double 1.16666666666667
.DN1_6:     .double -0.16666666666667
.DN7_6:     .double -1.16666666666667
.D11_6:     .double 1.83333333333333
.D13_12:    .double 1.08333333333333
.D1e36:     .double 1e-36
