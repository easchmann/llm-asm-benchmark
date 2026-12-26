.globl spark_weno
.p2align 4
spark_weno:
    pushq %rbp
    movq %rsp, %rbp
    subq $160, %rsp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Arguments (System V x86-64):
    # rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres, rcx = qm, r8 = qp
    
    movq %rdi, %r12                # r12 = n
    movq %rsi, %r13                # r13 = q
    movq %rdx, %r14                # r14 = flat
    movq %rcx, %r15                # r15 = qm
    
    movsd %xmm0, -16(%rbp)      # save smalldens
    movsd %xmm1, -24(%rbp)      # save smallpres
    movq %r8, -32(%rbp)          # save qp
    
    xorq %r10, %r10                # i = 0
    
.Li_loop:
    cmpq %r12, %r10
    jge .Li_end
    
    # Load flat[i]
    movsd (%r14, %r10, 8), %xmm15
    
    # Base output index: 7*i
    movq %r10, %r11
    imulq $7, %r11
    
    xorl %r9d, %r9d                # v = 0
    
.Lv_loop:
    cmpl $7, %r9d
    jge .Lv_end
    
    # Input index: 7*i + v
    movl %r11d, %eax
    addl %r9d, %eax
    
    # Load stencil points
    # Q(i,v) at index 7*(i+2)+v
    movq %r10, %rcx
    imulq $7, %rcx
    addq %r9, %rcx
    
    movsd -112(%r13, %rcx, 8), %xmm0    # s0 = Q(i-2,v)
    movsd -56(%r13, %rcx, 8), %xmm1     # s1 = Q(i-1,v)
    movsd (%r13, %rcx, 8), %xmm2        # s2 = Q(i,v)
    movsd 56(%r13, %rcx, 8), %xmm3      # s3 = Q(i+1,v)
    movsd 112(%r13, %rcx, 8), %xmm4     # s4 = Q(i+2,v)
    
    # Save stencil points
    movsd %xmm0, (%rsp)           # s0
    movsd %xmm1, 8(%rsp)       # s1
    movsd %xmm2, 16(%rsp)      # s2
    movsd %xmm3, 24(%rsp)      # s3
    movsd %xmm4, 32(%rsp)      # s4
    
    # Compute b1: 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    addsd %xmm6, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5            # t = s0-2*s1+s2
    
    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    mulsd .LC_4(%rip), %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm2, %xmm7
    mulsd .LC_3(%rip), %xmm7
    addsd %xmm7, %xmm6            # u = s0-4*s1+3*s2
    
    movsd %xmm5, %xmm7
    mulsd %xmm5, %xmm7
    mulsd .LC_13_12(%rip), %xmm7
    movsd %xmm6, %xmm8
    mulsd %xmm6, %xmm8
    mulsd .LC_0_25(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, 40(%rsp)      # b1
    
    # Compute b2: 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
    movsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    addsd %xmm6, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm3, %xmm5            # t
    
    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6            # u
    
    movsd %xmm5, %xmm7
    mulsd %xmm5, %xmm7
    mulsd .LC_13_12(%rip), %xmm7
    movsd %xmm6, %xmm8
    mulsd %xmm6, %xmm8
    mulsd .LC_0_25(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, 48(%rsp)      # b2
    
    # Compute b3: 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
    movsd %xmm2, %xmm5
    movsd %xmm3, %xmm6
    addsd %xmm6, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5            # t
    
    movsd %xmm2, %xmm6
    mulsd .LC_3(%rip), %xmm6
    movsd %xmm3, %xmm7
    mulsd .LC_4(%rip), %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm4, %xmm6            # u
    
    movsd %xmm5, %xmm7
    mulsd %xmm5, %xmm7
    mulsd .LC_13_12(%rip), %xmm7
    movsd %xmm6, %xmm8
    mulsd %xmm6, %xmm8
    mulsd .LC_0_25(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, 56(%rsp)      # b3
    
    # Compute tau = |b1 - b3|
    movsd 40(%rsp), %xmm5
    movsd 56(%rsp), %xmm6
    subsd %xmm6, %xmm5
    
    # Take absolute value
    xorpd %xmm7, %xmm7
    comisd %xmm7, %xmm5
    jge .L_tau_pos
    xorpd %xmm6, %xmm6
    subsd %xmm5, %xmm6
    movsd %xmm6, %xmm5
.L_tau_pos:
    movsd %xmm5, 64(%rsp)      # tau
    
    # Update b1, b2, b3
    movsd 40(%rsp), %xmm5
    addsd .LC_1e_36(%rip), %xmm5
    movsd 64(%rsp), %xmm6
    divsd %xmm5, %xmm6
    addsd .LC_1(%rip), %xmm6
    movsd %xmm6, 40(%rsp)      # b1 updated
    
    movsd 48(%rsp), %xmm5
    addsd .LC_1e_36(%rip), %xmm5
    movsd 64(%rsp), %xmm6
    divsd %xmm5, %xmm6
    addsd .LC_1(%rip), %xmm6
    movsd %xmm6, 48(%rsp)      # b2 updated
    
    movsd 56(%rsp), %xmm5
    addsd .LC_1e_36(%rip), %xmm5
    movsd 64(%rsp), %xmm6
    divsd %xmm5, %xmm6
    addsd .LC_1(%rip), %xmm6
    movsd %xmm6, 56(%rsp)      # b3 updated
    
    # Compute up weights: a1=0.1*b1, a2=0.6*b2, a3=0.3*b3
    movsd 40(%rsp), %xmm5
    mulsd .LC_0_1(%rip), %xmm5
    movsd %xmm5, 72(%rsp)      # a1
    
    movsd 48(%rsp), %xmm5
    mulsd .LC_0_6(%rip), %xmm5
    movsd %xmm5, 80(%rsp)      # a2
    
    movsd 56(%rsp), %xmm5
    mulsd .LC_0_3(%rip), %xmm5
    movsd %xmm5, 88(%rsp)      # a3
    
    # inv = 1/(a1+a2+a3)
    movsd 72(%rsp), %xmm5
    addsd 80(%rsp), %xmm5
    addsd 88(%rsp), %xmm5
    movsd .LC_1(%rip), %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, 96(%rsp)      # inv
    
    # Compute up
    movsd (%rsp), %xmm0           # s0
    movsd 8(%rsp), %xmm1       # s1
    movsd 16(%rsp), %xmm2      # s2
    movsd 24(%rsp), %xmm3      # s3
    movsd 32(%rsp), %xmm4      # s4
    
    # Stencil 1
    movsd %xmm0, %xmm5
    mulsd .LC_2_6(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd .LC_m7_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd .LC_11_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    
    movsd 72(%rsp), %xmm6
    mulsd 96(%rsp), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, 104(%rsp)     # Temporary for up computation
    
    # Stencil 2
    movsd %xmm1, %xmm5
    mulsd .LC_m1_6(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd .LC_5_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd .LC_2_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    
    movsd 80(%rsp), %xmm6
    mulsd 96(%rsp), %xmm6
    mulsd %xmm6, %xmm5
    addsd 104(%rsp), %xmm5
    movsd %xmm5, 104(%rsp)
    
    # Stencil 3
    movsd %xmm2, %xmm5
    mulsd .LC_2_6(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd .LC_5_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd .LC_m1_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    
    movsd 88(%rsp), %xmm6
    mulsd 96(%rsp), %xmm6
    mulsd %xmm6, %xmm5
    addsd 104(%rsp), %xmm5
    
    # up = f*up + (1-f)*s2
    movsd %xmm15, %xmm6           # f
    movsd .LC_1(%rip), %xmm7
    subsd %xmm6, %xmm7            # 1-f
    mulsd %xmm6, %xmm5
    movsd %xmm2, %xmm8            # s2
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5
    movsd %xmm5, 104(%rsp)     # up
    
    # Compute um weights: a1=0.3*b1, a2=0.6*b2, a3=0.1*b3
    movsd 40(%rsp), %xmm5
    mulsd .LC_0_3(%rip), %xmm5
    movsd %xmm5, 72(%rsp)
    
    movsd 48(%rsp), %xmm5
    mulsd .LC_0_6(%rip), %xmm5
    movsd %xmm5, 80(%rsp)
    
    movsd 56(%rsp), %xmm5
    mulsd .LC_0_1(%rip), %xmm5
    movsd %xmm5, 88(%rsp)
    
    # inv = 1/(a1+a2+a3)
    movsd 72(%rsp), %xmm5
    addsd 80(%rsp), %xmm5
    addsd 88(%rsp), %xmm5
    movsd .LC_1(%rip), %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, 96(%rsp)
    
    # Compute um
    movsd (%rsp), %xmm0
    movsd 8(%rsp), %xmm1
    movsd 16(%rsp), %xmm2
    movsd 24(%rsp), %xmm3
    movsd 32(%rsp), %xmm4
    
    # Stencil 1
    movsd %xmm0, %xmm5
    mulsd .LC_m1_6(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd .LC_5_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd .LC_2_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    
    movsd 72(%rsp), %xmm6
    mulsd 96(%rsp), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, 112(%rsp)
    
    # Stencil 2
    movsd %xmm1, %xmm5
    mulsd .LC_2_6(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd .LC_5_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd .LC_m1_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    
    movsd 80(%rsp), %xmm6
    mulsd 96(%rsp), %xmm6
    mulsd %xmm6, %xmm5
    addsd 112(%rsp), %xmm5
    movsd %xmm5, 112(%rsp)
    
    # Stencil 3
    movsd %xmm2, %xmm5
    mulsd .LC_11_6(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd .LC_m7_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd .LC_2_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    
    movsd 88(%rsp), %xmm6
    mulsd 96(%rsp), %xmm6
    mulsd %xmm6, %xmm5
    addsd 112(%rsp), %xmm5
    
    # um = f*um + (1-f)*s2
    movsd %xmm15, %xmm6
    movsd .LC_1(%rip), %xmm7
    subsd %xmm6, %xmm7
    mulsd %xmm6, %xmm5
    movsd %xmm2, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5
    movsd %xmm5, 112(%rsp)     # um
    
    # Check monotonicity
    movsd 104(%rsp), %xmm5     # up
    movsd 16(%rsp), %xmm6      # s2
    subsd %xmm6, %xmm5            # up - s2
    
    movsd 16(%rsp), %xmm6      # s2
    movsd 112(%rsp), %xmm7     # um
    subsd %xmm7, %xmm6            # s2 - um
    
    mulsd %xmm6, %xmm5            # (up-s2)*(s2-um)
    
    xorpd %xmm6, %xmm6
    comisd %xmm6, %xmm5
    jle .L_set_mono
    
    # Not monotone, use computed values
    movsd 104(%rsp), %xmm10    # up
    movsd 112(%rsp), %xmm11    # um
    jmp .L_store
    
.L_set_mono:
    # Set to s2
    movsd 16(%rsp), %xmm10     # s2
    movsd 16(%rsp), %xmm11     # s2
    
.L_store:
    # Store in qp[7*i+v] and qm[7*i+v]
    movq -32(%rbp), %r8          # qp pointer
    movsd %xmm10, (%r8, %rax, 8)   # qp[7*i+v]
    movsd %xmm11, (%r15, %rax, 8)  # qm[7*i+v]
    
    incl %r9d
    jmp .Lv_loop
    
.Lv_end:
    # Apply density/pressure constraints
    movq -32(%rbp), %r8          # qp
    movl %r11d, %eax
    
    # Check qp density
    movsd (%r8, %rax, 8), %xmm0
    movsd -16(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jge .Lqp_dens_ok
    movsd %xmm1, (%r8, %rax, 8)
.Lqp_dens_ok:
    
    # Check qp pressure (offset 4 = +32 bytes in 8-byte units)
    movsd 32(%r8, %rax, 8), %xmm0
    movsd -24(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jge .Lqp_pres_ok
    movsd %xmm1, 32(%r8, %rax, 8)
.Lqp_pres_ok:
    
    # Check qm density
    movsd (%r15, %rax, 8), %xmm0
    movsd -16(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jge .Lqm_dens_ok
    movsd %xmm1, (%r15, %rax, 8)
.Lqm_dens_ok:
    
    # Check qm pressure
    movsd 32(%r15, %rax, 8), %xmm0
    movsd -24(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jge .Lqm_pres_ok
    movsd %xmm1, 32(%r15, %rax, 8)
.Lqm_pres_ok:
    
    incq %r10
    jmp .Li_loop
    
.Li_end:
    addq $160, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 8
.LC_1: .double 1.0
.LC_0_1: .double 0.1
.LC_0_3: .double 0.3
.LC_0_6: .double 0.6
.LC_0_25: .double 0.25
.LC_1e_36: .double 1e-36
.LC_2: .double 2.0
.LC_3: .double 3.0
.LC_4: .double 4.0
.LC_13_12: .double 1.08333333333333333333
.LC_2_6: .double 0.33333333333333333333
.LC_5_6: .double 0.83333333333333333333
.LC_11_6: .double 1.83333333333333333333
.LC_m1_6: .double -0.16666666666666666667
.LC_m7_6: .double -1.16666666666666666667
