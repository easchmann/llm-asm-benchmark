.section .rodata
.align 8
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
.LC_negmask: .quad 0x8000000000000000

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
    sub $80, %rsp
    
    mov %rdi, %r12              # r12 = n
    mov %rsi, %r13              # r13 = q
    mov %rdx, %r14              # r14 = flat
    movsd %xmm0, -8(%rbp)       # smalldens
    movsd %xmm1, -16(%rbp)      # smallpres
    mov %rcx, %r15              # r15 = qm
    mov %r8, -24(%rbp)          # qp
    
    xor %rbx, %rbx              # rbx = i = 0
    
.Li_loop:
    cmp %r12, %rbx
    jge .Li_done
    
    # Load flat[i]
    movsd (%r14,%rbx,8), %xmm15 # xmm15 = f
    
    xor %r10, %r10              # r10 = v = 0
    
.Lv_loop:
    cmp $7, %r10
    jge .Lv_done
    
    # Calculate indices for q array
    # Q(i, v) = q[7*(i+2)+v], each element is 8 bytes
    # Base offset for cell i+2: (7*(i+2))*8 = 56*(i+2)
    # We'll compute offsets relative to (7*i + v)*8
    
    mov %rbx, %rax
    add $2, %rax                # i+2
    imul $56, %rax              # 56*(i+2) = 7*8*(i+2)
    add %r10, %rax
    shl $3, %rax                # (*8)
    
    # Load s0=Q(i-2,v), s1=Q(i-1,v), s2=Q(i,v), s3=Q(i+1,v), s4=Q(i+2,v)
    movsd -112(%r13,%rax), %xmm0    # s0: offset -2*56 = -112
    movsd -56(%r13,%rax), %xmm1     # s1: offset -1*56 = -56
    movsd (%r13,%rax), %xmm2        # s2: offset 0
    movsd 56(%r13,%rax), %xmm3      # s3: offset +1*56 = 56
    movsd 112(%r13,%rax), %xmm4     # s4: offset +2*56 = 112
    
    # Compute b1 = 13/12*(s0-2*s1+s2)^2 + 0.25*(s0-4*s1+3*s2)^2
    movsd %xmm0, %xmm5
    movsd .LC0(%rip), %xmm8
    mulsd %xmm1, %xmm8
    subsd %xmm8, %xmm5
    addsd %xmm2, %xmm5          # t = s0 - 2*s1 + s2
    
    movsd %xmm0, %xmm6
    movsd .LC1(%rip), %xmm8
    mulsd %xmm1, %xmm8
    subsd %xmm8, %xmm6
    movsd .LC2(%rip), %xmm8
    mulsd %xmm2, %xmm8
    addsd %xmm8, %xmm6          # u = s0 - 4*s1 + 3*s2
    
    movsd %xmm5, %xmm7
    mulsd %xmm5, %xmm7          # t*t
    movsd .LC3(%rip), %xmm8
    movsd .LC4(%rip), %xmm9
    divsd %xmm9, %xmm8          # 13/12
    mulsd %xmm8, %xmm7
    
    movsd %xmm6, %xmm8
    mulsd %xmm6, %xmm8          # u*u
    mulsd .LC5(%rip), %xmm8     # 0.25*u*u
    addsd %xmm8, %xmm7          # b1
    
    movsd %xmm7, -32(%rbp)      # save b1
    
    # Compute b2 = 13/12*(s1-2*s2+s3)^2 + 0.25*(s1-s3)^2
    movsd %xmm1, %xmm5
    movsd .LC0(%rip), %xmm8
    mulsd %xmm2, %xmm8
    subsd %xmm8, %xmm5
    addsd %xmm3, %xmm5          # t = s1 - 2*s2 + s3
    
    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6          # u = s1 - s3
    
    movsd %xmm5, %xmm7
    mulsd %xmm5, %xmm7
    movsd .LC3(%rip), %xmm8
    movsd .LC4(%rip), %xmm9
    divsd %xmm9, %xmm8
    mulsd %xmm8, %xmm7
    
    movsd %xmm6, %xmm8
    mulsd %xmm6, %xmm8
    mulsd .LC5(%rip), %xmm8
    addsd %xmm8, %xmm7          # b2
    
    movsd %xmm7, -40(%rbp)      # save b2
    
    # Compute b3 = 13/12*(s2-2*s3+s4)^2 + 0.25*(3*s2-4*s3+s4)^2
    movsd %xmm2, %xmm5
    movsd .LC0(%rip), %xmm8
    mulsd %xmm3, %xmm8
    subsd %xmm8, %xmm5
    addsd %xmm4, %xmm5          # t = s2 - 2*s3 + s4
    
    movsd %xmm2, %xmm6
    movsd .LC2(%rip), %xmm8
    mulsd %xmm6, %xmm8
    movsd .LC1(%rip), %xmm9
    mulsd %xmm3, %xmm9
    subsd %xmm9, %xmm8
    addsd %xmm4, %xmm8          # u = 3*s2 - 4*s3 + s4
    movsd %xmm8, %xmm6
    
    movsd %xmm5, %xmm7
    mulsd %xmm5, %xmm7
    movsd .LC3(%rip), %xmm8
    movsd .LC4(%rip), %xmm9
    divsd %xmm9, %xmm8
    mulsd %xmm8, %xmm7
    
    movsd %xmm6, %xmm8
    mulsd %xmm6, %xmm8
    mulsd .LC5(%rip), %xmm8
    addsd %xmm8, %xmm7          # b3
    
    movsd %xmm7, -48(%rbp)      # save b3
    
    # Compute tau = |b1 - b3|
    movsd -32(%rbp), %xmm5      # b1
    movsd -48(%rbp), %xmm6      # b3
    subsd %xmm6, %xmm5          # b1 - b3
    
    xorpd %xmm6, %xmm6
    comisd %xmm6, %xmm5
    jae .Ltau_pos
    movsd .LC_negmask(%rip), %xmm6
    xorpd %xmm6, %xmm5
.Ltau_pos:
    movsd %xmm5, -56(%rbp)      # save tau
    
    # Update b1, b2, b3
    movsd -32(%rbp), %xmm5      # b1
    movsd .LC8(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd -56(%rbp), %xmm7      # tau
    divsd %xmm5, %xmm7
    movsd .LC6(%rip), %xmm6
    addsd %xmm6, %xmm7
    movsd %xmm7, -32(%rbp)      # b1 = 1 + tau/(b1+1e-36)
    
    movsd -40(%rbp), %xmm5      # b2
    movsd .LC8(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd -56(%rbp), %xmm7      # tau
    divsd %xmm5, %xmm7
    movsd .LC6(%rip), %xmm6
    addsd %xmm6, %xmm7
    movsd %xmm7, -40(%rbp)      # b2 = 1 + tau/(b2+1e-36)
    
    movsd -48(%rbp), %xmm5      # b3
    movsd .LC8(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd -56(%rbp), %xmm7      # tau
    divsd %xmm5, %xmm7
    movsd .LC6(%rip), %xmm6
    addsd %xmm6, %xmm7
    movsd %xmm7, -48(%rbp)      # b3 = 1 + tau/(b3+1e-36)
    
    # Compute up (right interpolation)
    movsd -32(%rbp), %xmm5      # b1
    mulsd .LC9(%rip), %xmm5     # a1 = 0.1*b1
    
    movsd -40(%rbp), %xmm6      # b2
    mulsd .LC7(%rip), %xmm6     # a2 = 0.6*b2
    
    movsd -48(%rbp), %xmm7      # b3
    mulsd .LC10(%rip), %xmm7    # a3 = 0.3*b3
    
    movsd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    addsd %xmm7, %xmm8          # a1+a2+a3
    movsd .LC6(%rip), %xmm9
    divsd %xmm8, %xmm9          # inv = 1/(a1+a2+a3)
    
    # First stencil: 2/6*s0 - 7/6*s1 + 11/6*s2
    movsd %xmm0, %xmm10
    mulsd .LC11(%rip), %xmm10   # 2/6*s0
    
    movsd %xmm1, %xmm11
    mulsd .LC12(%rip), %xmm11   # 7/6*s1
    movsd .LC_negmask(%rip), %xmm12
    xorpd %xmm12, %xmm11        # negate
    addsd %xmm11, %xmm10
    
    movsd %xmm2, %xmm11
    mov $11, %rax
    mov $6, %rcx
    cvtsi2sd %rax, %xmm12
    cvtsi2sd %rcx, %xmm13
    divsd %xmm13, %xmm12
    mulsd %xmm12, %xmm11
    addsd %xmm11, %xmm10
    
    mulsd %xmm5, %xmm10         # a1 * stencil1
    mulsd %xmm9, %xmm10         # inv * a1 * stencil1
    movsd %xmm10, -64(%rbp)
    
    # Second stencil: -1/6*s1 + 5/6*s2 + 2/6*s3
    movsd %xmm1, %xmm10
    mov $-1, %rax
    mov $6, %rcx
    cvtsi2sd %rax, %xmm11
    cvtsi2sd %rcx, %xmm12
    divsd %xmm12, %xmm11
    mulsd %xmm11, %xmm10
    
    movsd %xmm2, %xmm11
    mov $5, %rax
    mov $6, %rcx
    cvtsi2sd %rax, %xmm12
    cvtsi2sd %rcx, %xmm13
    divsd %xmm13, %xmm12
    mulsd %xmm12, %xmm11
    addsd %xmm11, %xmm10
    
    movsd %xmm3, %xmm11
    mulsd .LC11(%rip), %xmm11
    addsd %xmm11, %xmm10
    
    mulsd %xmm6, %xmm10         # a2 * stencil2
    mulsd %xmm9, %xmm10         # inv * a2 * stencil2
    
    movsd -64(%rbp), %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm10, -64(%rbp)
    
    # Third stencil: 2/6*s2 + 5/6*s3 - 1/6*s4
    movsd %xmm2, %xmm10
    mulsd .LC11(%rip), %xmm10
    
    movsd %xmm3, %xmm11
    mov $5, %rax
    mov $6, %rcx
    cvtsi2sd %rax, %xmm12
    cvtsi2sd %rcx, %xmm13
    divsd %xmm13, %xmm12
    mulsd %xmm12, %xmm11
    addsd %xmm11, %xmm10
    
    movsd %xmm4, %xmm11
    mov $-1, %rax
    mov $6, %rcx
    cvtsi2sd %rax, %xmm12
    cvtsi2sd %rcx, %xmm13
    divsd %xmm13, %xmm12
    mulsd %xmm12, %xmm11
    addsd %xmm11, %xmm10
    
    mulsd %xmm7, %xmm10         # a3 * stencil3
    mulsd %xmm9, %xmm10         # inv * a3 * stencil3
    
    movsd -64(%rbp), %xmm11
    addsd %xmm11, %xmm10        # up before flat
    
    # Apply flat: up = f*up + (1-f)*s2
    movsd %xmm15, %xmm11        # f
    mulsd %xmm11, %xmm10        # f*up
    
    movsd .LC6(%rip), %xmm12
    subsd %xmm11, %xmm12        # 1-f
    movsd %xmm2, %xmm13
    mulsd %xmm12, %xmm13        # (1-f)*s2
    addsd %xmm13, %xmm10        # up
    
    movsd %xmm10, -64(%rbp)     # save up
    
    # Compute um (left interpolation)
    movsd -32(%rbp), %xmm5      # b1
    mulsd .LC10(%rip), %xmm5    # a1 = 0.3*b1
    
    movsd -40(%rbp), %xmm6      # b2
    mulsd .LC7(%rip), %xmm6     # a2 = 0.6*b2
    
    movsd -48(%rbp), %xmm7      # b3
    mulsd .LC9(%rip), %xmm7     # a3 = 0.1*b3
    
    movsd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    addsd %xmm7, %xmm8
    movsd .LC6(%rip), %xmm9
    divsd %xmm8, %xmm9          # inv
    
    # First stencil: -1/6*s0 + 5/6*s1 + 2/6*s2
    movsd %xmm0, %xmm10
    mov $-1, %rax
    mov $6, %rcx
    cvtsi2sd %rax, %xmm11
    cvtsi2sd %rcx, %xmm12
    divsd %xmm12, %xmm11
    mulsd %xmm11, %xmm10
    
    movsd %xmm1, %xmm11
    mov $5, %rax
    mov $6, %rcx
    cvtsi2sd %rax, %xmm12
    cvtsi2sd %rcx, %xmm13
    divsd %xmm13, %xmm12
    mulsd %xmm12, %xmm11
    addsd %xmm11, %xmm10
    
    movsd %xmm2, %xmm11
    mulsd .LC11(%rip), %xmm11
    addsd %xmm11, %xmm10
    
    mulsd %xmm5, %xmm10         # a1 * stencil1
    mulsd %xmm9, %xmm10         # inv * a1 * stencil1
    movsd %xmm10, -72(%rbp)
    
    # Second stencil: 2/6*s1 + 5/6*s2 - 1/6*s3
    movsd %xmm1, %xmm10
    mulsd .LC11(%rip), %xmm10
    
    movsd %xmm2, %xmm11
    mov $5, %rax
    mov $6, %rcx
    cvtsi2sd %rax, %xmm12
    cvtsi2sd %rcx, %xmm13
    divsd %xmm13, %xmm12
    mulsd %xmm12, %xmm11
    addsd %xmm11, %xmm10
    
    movsd %xmm3, %xmm11
    mov $-1, %rax
    mov $6, %rcx
    cvtsi2sd %rax, %xmm12
    cvtsi2sd %rcx, %xmm13
    divsd %xmm13, %xmm12
    mulsd %xmm12, %xmm11
    addsd %xmm11, %xmm10
    
    mulsd %xmm6, %xmm10
    mulsd %xmm9, %xmm10
    
    movsd -72(%rbp), %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm10, -72(%rbp)
    
    # Third stencil: 11/6*s2 - 7/6*s3 + 2/6*s4
    movsd %xmm2, %xmm10
    mov $11, %rax
    mov $6, %rcx
    cvtsi2sd %rax, %xmm11
    cvtsi2sd %rcx, %xmm12
    divsd %xmm12, %xmm11
    mulsd %xmm11, %xmm10
    
    movsd %xmm3, %xmm11
    mulsd .LC12(%rip), %xmm11
    movsd .LC_negmask(%rip), %xmm12
    xorpd %xmm12, %xmm11
    addsd %xmm11, %xmm10
    
    movsd %xmm4, %xmm11
    mulsd .LC11(%rip), %xmm11
    addsd %xmm11, %xmm10
    
    mulsd %xmm7, %xmm10
    mulsd %xmm9, %xmm10
    
    movsd -72(%rbp), %xmm11
    addsd %xmm11, %xmm10        # um before flat
    
    # Apply flat: um = f*um + (1-f)*s2
    movsd %xmm15, %xmm11        # f
    mulsd %xmm11, %xmm10        # f*um
    
    movsd .LC6(%rip), %xmm12
    subsd %xmm11, %xmm12        # 1-f
    movsd %xmm2, %xmm13
    mulsd %xmm12, %xmm13        # (1-f)*s2
    addsd %xmm13, %xmm10        # um
    
    movsd %xmm10, -72(%rbp)     # save um
    
    # Monotonicity check
    movsd -64(%rbp), %xmm10     # up
    movsd %xmm2, %xmm11
    subsd %xmm11, %xmm10        # up - s2
    
    movsd %xmm2, %xmm11
    movsd -72(%rbp), %xmm12     # um
    subsd %xmm12, %xmm11        # s2 - um
    
    mulsd %xmm11, %xmm10        # (up-s2)*(s2-um)
    
    xorpd %xmm11, %xmm11
    comisd %xmm11, %xmm10
    ja .Lmonotone
    
    # Not monotone
    movsd %xmm2, -64(%rbp)
    movsd %xmm2, -72(%rbp)
    
.Lmonotone:
    # Store results to qp and qm
    # qp[7*i+v] and qm[7*i+v]
    mov %rbx, %rax
    imul $7, %rax               # 7*i
    add %r10, %rax
    shl $3, %rax                # (7*i+v)*8
    
    mov -24(%rbp), %rsi         # qp
    movsd -64(%rbp), %xmm10
    movsd %xmm10, (%rsi,%rax)
    
    movsd -72(%rbp), %xmm10
    movsd %xmm10, (%r15,%rax)
    
    inc %r10
    jmp .Lv_loop
    
.Lv_done:
    # Post-processing: check density and pressure floors
    mov %rbx, %rax
    imul $7, %rax               # 7*i
    shl $3, %rax                # (7*i)*8
    
    mov -24(%rbp), %rsi         # qp
    
    # Check qp density (variable 0)
    movsd (%rsi,%rax), %xmm10
    movsd -8(%rbp), %xmm11
    comisd %xmm11, %xmm10
    jae .Lqp_dens_ok
    movsd -8(%rbp), %xmm10
    movsd %xmm10, (%rsi,%rax)
.Lqp_dens_ok:
    
    # Check qp pressure (variable 4, offset 32 = 4*8)
    lea 32(%rax), %rcx
    movsd (%rsi,%rcx), %xmm10
    movsd -16(%rbp), %xmm11
    comisd %xmm11, %xmm10
    jae .Lqp_pres_ok
    movsd -16(%rbp), %xmm10
    movsd %xmm10, (%rsi,%rcx)
.Lqp_pres_ok:
    
    # Check qm density (variable 0)
    movsd (%r15,%rax), %xmm10
    movsd -8(%rbp), %xmm11
    comisd %xmm11, %xmm10
    jae .Lqm_dens_ok
    movsd -8(%rbp), %xmm10
    movsd %xmm10, (%r15,%rax)
.Lqm_dens_ok:
    
    # Check qm pressure (variable 4, offset 32 = 4*8)
    lea 32(%rax), %rcx
    movsd (%r15,%rcx), %xmm10
    movsd -16(%rbp), %xmm11
    comisd %xmm11, %xmm10
    jae .Lqm_pres_ok
    movsd -16(%rbp), %xmm10
    movsd %xmm10, (%r15,%rcx)
.Lqm_pres_ok:
    
    inc %rbx
    jmp .Li_loop
    
.Li_done:
    add $80, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
