.section .rodata
.align 16
.LC0: .double 2.0
.LC1: .double 4.0
.LC2: .double 3.0
.LC3: .double 13.0
.LC4: .double 12.0
.LC5: .double 0.25
.LC6: .double 1.0
.LC7: .double 0.6
.LC8: .double 1e-36
.LC9: .double 0.1
.LC10: .double 0.3
.LC11: .double 0.166666666666667
.LC12: .double 0.833333333333333
.LC13: .double 0.333333333333333

.text
.globl spark_weno
.type spark_weno, @function

spark_weno:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $128, %rsp
    
    mov %rdi, -8(%rbp)          # n
    mov %rsi, -16(%rbp)         # q
    mov %rdx, -24(%rbp)         # flat
    movsd %xmm0, -32(%rbp)      # smalldens
    movsd %xmm1, -40(%rbp)      # smallpres
    mov %rcx, -48(%rbp)         # qm
    mov %r8, -56(%rbp)          # qp
    
    xor %r12, %r12              # i = 0
    jmp .Li_check
    
.Li_loop:
    # Load flat[i]
    mov -24(%rbp), %r13
    movsd (%r13,%r12,8), %xmm14 # f
    
    xor %r14, %r14              # v = 0
    jmp .Lv_check
    
.Lv_loop:
    # Compute indices for q array
    # s0 = Q(i-2, v) = q[7*((i-2)+2)+v] = q[7*i+v]
    # s1 = Q(i-1, v) = q[7*((i-1)+2)+v] = q[7*(i+1)+v]
    # s2 = Q(i, v) = q[7*((i)+2)+v] = q[7*(i+2)+v]
    # s3 = Q(i+1, v) = q[7*((i+1)+2)+v] = q[7*(i+3)+v]
    # s4 = Q(i+2, v) = q[7*((i+2)+2)+v] = q[7*(i+4)+v]
    
    mov -16(%rbp), %r13
    mov %r12, %r15
    add %r12, %r15
    add %r12, %r15              # r15 = 2*i
    
    mov %r15, %rax
    imul $7, %rax
    add %r14, %rax              # index for s0 (7*i+v)
    movsd (%r13,%rax,8), %xmm0  # s0
    
    lea 7(%rax), %rbx
    movsd (%r13,%rbx,8), %xmm1  # s1
    
    lea 14(%rax), %rbx
    movsd (%r13,%rbx,8), %xmm2  # s2
    
    lea 21(%rax), %rbx
    movsd (%r13,%rbx,8), %xmm3  # s3
    
    lea 28(%rax), %rbx
    movsd (%r13,%rbx,8), %xmm4  # s4
    
    # Compute b1, b2, b3
    # b1 computation
    movsd %xmm0, %xmm5
    subsd %xmm1, %xmm5
    subsd %xmm1, %xmm5
    addsd %xmm2, %xmm5          # t = s0 - 2*s1 + s2
    
    movsd %xmm0, %xmm6
    subsd %xmm1, %xmm6
    subsd %xmm1, %xmm6
    subsd %xmm1, %xmm6
    subsd %xmm1, %xmm6
    addsd %xmm2, %xmm6
    addsd %xmm2, %xmm6
    addsd %xmm2, %xmm6          # u = s0 - 4*s1 + 3*s2
    
    movsd %xmm5, %xmm7
    mulsd %xmm5, %xmm7          # t*t
    movsd .LC3(%rip), %xmm8
    divsd .LC4(%rip), %xmm8     # 13/12
    mulsd %xmm8, %xmm7
    
    movsd %xmm6, %xmm8
    mulsd %xmm6, %xmm8          # u*u
    mulsd .LC5(%rip), %xmm8     # 0.25*u*u
    addsd %xmm8, %xmm7          # b1
    
    movsd %xmm7, -64(%rbp)      # save b1
    
    # b2 computation
    movsd %xmm1, %xmm5
    subsd %xmm2, %xmm5
    subsd %xmm2, %xmm5
    addsd %xmm3, %xmm5          # t = s1 - 2*s2 + s3
    
    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6          # u = s1 - s3
    
    movsd %xmm5, %xmm7
    mulsd %xmm5, %xmm7
    movsd .LC3(%rip), %xmm8
    divsd .LC4(%rip), %xmm8
    mulsd %xmm8, %xmm7
    
    movsd %xmm6, %xmm8
    mulsd %xmm6, %xmm8
    mulsd .LC5(%rip), %xmm8
    addsd %xmm8, %xmm7          # b2
    
    movsd %xmm7, -72(%rbp)      # save b2
    
    # b3 computation
    movsd %xmm2, %xmm5
    subsd %xmm3, %xmm5
    subsd %xmm3, %xmm5
    addsd %xmm4, %xmm5          # t = s2 - 2*s3 + s4
    
    movsd %xmm2, %xmm6
    mulsd .LC2(%rip), %xmm6
    subsd %xmm3, %xmm6
    subsd %xmm3, %xmm6
    subsd %xmm3, %xmm6
    subsd %xmm3, %xmm6
    addsd %xmm4, %xmm6          # u = 3*s2 - 4*s3 + s4
    
    movsd %xmm5, %xmm7
    mulsd %xmm5, %xmm7
    movsd .LC3(%rip), %xmm8
    divsd .LC4(%rip), %xmm8
    mulsd %xmm8, %xmm7
    
    movsd %xmm6, %xmm8
    mulsd %xmm6, %xmm8
    mulsd .LC5(%rip), %xmm8
    addsd %xmm8, %xmm7          # b3
    
    movsd %xmm7, -80(%rbp)      # save b3
    
    # Compute tau
    movsd -64(%rbp), %xmm5      # b1
    movsd -80(%rbp), %xmm6      # b3
    subsd %xmm6, %xmm5          # tau = b1 - b3
    
    xorpd %xmm6, %xmm6
    comisd %xmm6, %xmm5
    jae .Ltau_pos
    subsd %xmm5, %xmm6
    movsd %xmm6, %xmm5          # tau = -tau
.Ltau_pos:
    movsd %xmm5, -88(%rbp)      # save tau
    
    # Update b1, b2, b3
    movsd -64(%rbp), %xmm5      # b1
    movsd .LC8(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd -88(%rbp), %xmm7      # tau
    divsd %xmm5, %xmm7
    movsd .LC6(%rip), %xmm6
    addsd %xmm6, %xmm7
    movsd %xmm7, -64(%rbp)      # b1 = 1 + tau/(b1+1e-36)
    
    movsd -72(%rbp), %xmm5      # b2
    movsd .LC8(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd -88(%rbp), %xmm7      # tau
    divsd %xmm5, %xmm7
    movsd .LC6(%rip), %xmm6
    addsd %xmm6, %xmm7
    movsd %xmm7, -72(%rbp)      # b2 = 1 + tau/(b2+1e-36)
    
    movsd -80(%rbp), %xmm5      # b3
    movsd .LC8(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd -88(%rbp), %xmm7      # tau
    divsd %xmm5, %xmm7
    movsd .LC6(%rip), %xmm6
    addsd %xmm6, %xmm7
    movsd %xmm7, -80(%rbp)      # b3 = 1 + tau/(b3+1e-36)
    
    # Compute up (right interpolation)
    movsd -64(%rbp), %xmm5      # b1
    mulsd .LC9(%rip), %xmm5     # 0.1*b1
    
    movsd -72(%rbp), %xmm6      # b2
    mulsd .LC7(%rip), %xmm6     # 0.6*b2
    
    movsd -80(%rbp), %xmm7      # b3
    mulsd .LC10(%rip), %xmm7    # 0.3*b3
    
    movsd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    addsd %xmm7, %xmm8          # a1+a2+a3
    movsd .LC6(%rip), %xmm9
    divsd %xmm8, %xmm9          # inv
    
    # up = inv*a1*(2/6*s0 - 7/6*s1 + 11/6*s2) + inv*a2*(-1/6*s1 + 5/6*s2 + 2/6*s3) + inv*a3*(2/6*s2 + 5/6*s3 - 1/6*s4)
    movsd %xmm0, %xmm10
    mulsd .LC11(%rip), %xmm10   # 2/6*s0
    movsd %xmm1, %xmm11
    mulsd .LC12(%rip), %xmm11
    negsd %xmm11                # -7/6*s1
    addsd %xmm11, %xmm10
    movsd %xmm2, %xmm11
    mulsd .LC12(%rip), %xmm11
    addsd %xmm10, %xmm11        # 11/6 actually computed as negative of the above
    
    # Correct computation:
    movsd %xmm0, %xmm10
    mulsd .LC11(%rip), %xmm10   # 2/6*s0
    
    movsd %xmm1, %xmm11
    movsd .LC12(%rip), %xmm12
    mulsd %xmm12, %xmm11
    negsd %xmm11                # -7/6*s1
    addsd %xmm11, %xmm10
    
    movsd %xmm2, %xmm11
    mov $11, %rax
    mov $6, %rbx
    cvtsi2sd %rax, %xmm12
    cvtsi2sd %rbx, %xmm13
    divsd %xmm13, %xmm12        # 11/6
    mulsd %xmm12, %xmm11
    addsd %xmm11, %xmm10        # term1 for a1
    
    mulsd %xmm5, %xmm10         # a1*term1
    mulsd %xmm9, %xmm10         # inv*a1*term1
    movsd %xmm10, -96(%rbp)     # save contribution 1
    
    # Second term for up (a2)
    movsd %xmm1, %xmm10
    mov $-1, %rax
    mov $6, %rbx
    cvtsi2sd %rax, %xmm11
    cvtsi2sd %rbx, %xmm12
    divsd %xmm12, %xmm11        # -1/6
    mulsd %xmm11, %xmm10
    
    movsd %xmm2, %xmm11
    mov $5, %rax
    cvtsi2sd %rax, %xmm12
    mov $6, %rbx
    cvtsi2sd %rbx, %xmm13
    divsd %xmm13, %xmm12
    mulsd %xmm12, %xmm11
    addsd %xmm11, %xmm10
    
    movsd %xmm3, %xmm11
    mulsd .LC11(%rip), %xmm11   # 2/6*s3
    addsd %xmm11, %xmm10
    
    mulsd %xmm6, %xmm10         # a2*term2
    mulsd %xmm9, %xmm10         # inv*a2*term2
    
    movsd -96(%rbp), %xmm11
    addsd %xmm11, %xmm10
    
    # Third term for up (a3)
    movsd %xmm2, %xmm11
    mulsd .LC11(%rip), %xmm11   # 2/6*s2
    
    movsd %xmm3, %xmm12
    mov $5, %rax
    cvtsi2sd %rax, %xmm13
    mov $6, %rbx
    cvtsi2sd %rbx, %xmm14
    divsd %xmm14, %xmm13
    mulsd %xmm13, %xmm12
    addsd %xmm12, %xmm11
    
    movsd %xmm4, %xmm12
    mov $-1, %rax
    cvtsi2sd %rax, %xmm13
    mov $6, %rbx
    cvtsi2sd %rbx, %xmm14
    divsd %xmm14, %xmm13
    mulsd %xmm13, %xmm12
    addsd %xmm12, %xmm11
    
    mulsd %xmm7, %xmm11         # a3*term3
    mulsd %xmm9, %xmm11         # inv*a3*term3
    
    addsd %xmm11, %xmm10        # up before flat correction
    
    # Apply flat correction: up = f*up + (1-f)*s2
    movsd %xmm14, %xmm11        # reload flat[i]
    movsd -24(%rbp), %r13
    movsd (%r13,%r12,8), %xmm11
    
    movsd %xmm10, %xmm12
    mulsd %xmm11, %xmm12        # f*up
    
    movsd .LC6(%rip), %xmm13
    subsd %xmm11, %xmm13        # 1-f
    movsd %xmm2, %xmm14
    mulsd %xmm13, %xmm14        # (1-f)*s2
    
    addsd %xmm14, %xmm12        # up final
    movsd %xmm12, -104(%rbp)    # save up
    
    # Compute um (left interpolation)
    movsd -64(%rbp), %xmm5      # b1
    mulsd .LC10(%rip), %xmm5    # 0.3*b1
    
    movsd -72(%rbp), %xmm6      # b2
    mulsd .LC7(%rip), %xmm6     # 0.6*b2
    
    movsd -80(%rbp), %xmm7      # b3
    mulsd .LC9(%rip), %xmm7     # 0.1*b3
    
    movsd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    addsd %xmm7, %xmm8          # a1+a2+a3
    movsd .LC6(%rip), %xmm9
    divsd %xmm8, %xmm9          # inv
    
    # um = inv*a1*(-1/6*s0 + 5/6*s1 + 2/6*s2) + inv*a2*(2/6*s1 + 5/6*s2 - 1/6*s3) + inv*a3*(11/6*s2 - 7/6*s3 + 2/6*s4)
    movsd %xmm0, %xmm10
    mov $-1, %rax
    cvtsi2sd %rax, %xmm11
    mov $6, %rbx
    cvtsi2sd %rbx, %xmm12
    divsd %xmm12, %xmm11        # -1/6
    mulsd %xmm11, %xmm10
    
    movsd %xmm1, %xmm11
    mov $5, %rax
    cvtsi2sd %rax, %xmm12
    mov $6, %rbx
    cvtsi2sd %rbx, %xmm13
    divsd %xmm13, %xmm12
    mulsd %xmm12, %xmm11
    addsd %xmm11, %xmm10
    
    movsd %xmm2, %xmm11
    mulsd .LC11(%rip), %xmm11   # 2/6*s2
    addsd %xmm11, %xmm10        # term1 for a1
    
    mulsd %xmm5, %xmm10         # a1*term1
    mulsd %xmm9, %xmm10         # inv*a1*term1
    movsd %xmm10, -96(%rbp)     # save contribution 1
    
    # Second term for um (a2)
    movsd %xmm1, %xmm10
    mulsd .LC11(%rip), %xmm10   # 2/6*s1
    
    movsd %xmm2, %xmm11
    mov $5, %rax
    cvtsi2sd %rax, %xmm12
    mov $6, %rbx
    cvtsi2sd %rbx, %xmm13
    divsd %xmm13, %xmm12
    mulsd %xmm12, %xmm11
    addsd %xmm11, %xmm10
    
    movsd %xmm3, %xmm11
    mov $-1, %rax
    cvtsi2sd %rax, %xmm12
    mov $6, %rbx
    cvtsi2sd %rbx, %xmm13
    divsd %xmm13, %xmm12
    mulsd %xmm12, %xmm11
    addsd %xmm11, %xmm10        # term2 for a2
    
    mulsd %xmm6, %xmm10         # a2*term2
    mulsd %xmm9, %xmm10         # inv*a2*term2
    
    movsd -96(%rbp), %xmm11
    addsd %xmm11, %xmm10
    
    # Third term for um (a3)
    movsd %xmm2, %xmm11
    mov $11, %rax
    cvtsi2sd %rax, %xmm12
    mov $6, %rbx
    cvtsi2sd %rbx, %xmm13
    divsd %xmm13, %xmm12
    mulsd %xmm12, %xmm11        # 11/6*s2
    
    movsd %xmm3, %xmm12
    mulsd .LC12(%rip), %xmm12
    negsd %xmm12                # -7/6*s3
    addsd %xmm12, %xmm11
    
    movsd %xmm4, %xmm12
    mulsd .LC11(%rip), %xmm12   # 2/6*s4
    addsd %xmm12, %xmm11
    
    mulsd %xmm7, %xmm11         # a3*term3
    mulsd %xmm9, %xmm11         # inv*a3*term3
    
    addsd %xmm11, %xmm10        # um before flat correction
    
    # Apply flat correction: um = f*um + (1-f)*s2
    movsd -24(%rbp), %r13
    movsd (%r13,%r12,8), %xmm11 # f
    
    movsd %xmm10, %xmm12
    mulsd %xmm11, %xmm12        # f*um
    
    movsd .LC6(%rip), %xmm13
    subsd %xmm11, %xmm13        # 1-f
    movsd %xmm2, %xmm14
    mulsd %xmm13, %xmm14        # (1-f)*s2
    
    addsd %xmm14, %xmm12        # um final
    movsd %xmm12, -112(%rbp)    # save um
    
    # Monotonicity check: if ((up - s2) * (s2 - um) <= 0)
    movsd -104(%rbp), %xmm10    # up
    subsd %xmm2, %xmm10         # up - s2
    
    movsd %xmm2, %xmm11
    movsd -112(%rbp), %xmm12    # um
    subsd %xmm12, %xmm11        # s2 - um
    
    mulsd %xmm11, %xmm10        # (up - s2) * (s2 - um)
    
    xorpd %xmm11, %xmm11
    comisd %xmm11, %xmm10
    ja .Lmonotone
    
    # Not monotone: set up = um = s2
    movsd %xmm2, -104(%rbp)     # up = s2
    movsd %xmm2, -112(%rbp)     # um = s2
    
.Lmonotone:
    # Store qp[7*i + v] and qm[7*i + v]
    mov -48(%rbp), %r13         # qm
    mov -56(%rbp), %rsi         # qp
    
    mov %r12, %rax
    imul $7, %rax
    add %r14, %rax              # 7*i + v
    
    movsd -104(%rbp), %xmm10    # up
    movsd %xmm10, (%rsi,%rax,8) # qp[7*i+v] = up
    
    movsd -112(%rbp), %xmm10    # um
    movsd %xmm10, (%r13,%rax,8) # qm[7*i+v] = um
    
    inc %r14
    cmp $7, %r14
    jl .Lv_loop
    
    # Post-processing: enforce minimum density and pressure
    mov -48(%rbp), %r13         # qm
    mov -56(%rbp), %rsi         # qp
    
    mov %r12, %rax
    imul $7, %rax               # 7*i
    
    # Check qp[7*i + DENS]
    movsd (%rsi,%rax,8), %xmm10
    movsd -32(%rbp), %xmm11     # smalldens
    comisd %xmm11, %xmm10
    jae .Lqp_dens_ok
    movsd %xmm11, (%rsi,%rax,8)
.Lqp_dens_ok:
    
    # Check qp[7*i + PRES] (index 4)
    lea 32(%rax), %rbx
    movsd (%rsi,%rbx,8), %xmm10
    movsd -40(%rbp), %xmm11     # smallpres
    comisd %xmm11, %xmm10
    jae .Lqp_pres_ok
    movsd %xmm11, (%rsi,%rbx,8)
.Lqp_pres_ok:
    
    # Check qm[7*i + DENS]
    movsd (%r13,%rax,8), %xmm10
    movsd -32(%rbp), %xmm11     # smalldens
    comisd %xmm11, %xmm10
    jae .Lqm_dens_ok
    movsd %xmm11, (%r13,%rax,8)
.Lqm_dens_ok:
    
    # Check qm[7*i + PRES] (index 4)
    lea 32(%rax), %rbx
    movsd (%r13,%rbx,8), %xmm10
    movsd -40(%rbp), %xmm11     # smallpres
    comisd %xmm11, %xmm10
    jae .Lqm_pres_ok
    movsd %xmm11, (%r13,%rbx,8)
.Lqm_pres_ok:
    
    inc %r12
    mov -8(%rbp), %rax
    cmp %rax, %r12
    jl .Li_loop
    
.Li_check:
    mov -8(%rbp), %rax
    test %rax, %rax
    jg .Li_loop
    
    add $128, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
