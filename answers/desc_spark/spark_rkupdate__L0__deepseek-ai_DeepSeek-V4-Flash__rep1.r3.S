    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

spark_rkupdate:
    # Arguments:
    # rdi = n
    # rsi = s0
    # rdx = s
    # rcx = flux
    # xmm0 = dt
    # xmm1 = dx
    # xmm2 = c1
    # xmm3 = c2
    # xmm4 = c3
    # xmm5 = smalldens
    # xmm6 = smalle

    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $200, %rsp

    vmovsd %xmm0, -8(%rbp)   # dt
    vmovsd %xmm1, -16(%rbp)  # dx
    vmovsd %xmm2, -24(%rbp)  # c1
    vmovsd %xmm3, -32(%rbp)  # c2
    vmovsd %xmm4, -40(%rbp)  # c3
    vmovsd %xmm5, -48(%rbp)  # smalldens
    vmovsd %xmm6, -56(%rbp)  # smalle

    vmovsd -8(%rbp), %xmm0
    vdivsd -16(%rbp), %xmm0, %xmm0
    vmovsd %xmm0, -64(%rbp)  # r

    xorq %rax, %rax
    testq %rdi, %rdi
    jle .Lend

.Lloop:
    movq %rax, %r8
    imulq $6, %r8
    shlq $3, %r8              # 48*i bytes

    leaq (%rsi,%r8), %r9      # a
    leaq (%rdx,%r8), %r10     # b

    movq %rax, %r11
    imulq $5, %r11
    shlq $3, %r11             # 40*i bytes
    leaq (%rcx,%r11), %r12    # fl
    leaq 40(%r12), %r13       # fr

    # Load a[]
    vmovsd 0(%r9), %xmm7      # dens
    vmovsd 8(%r9), %xmm8      # vx
    vmulsd %xmm7, %xmm8, %xmm9
    vmovsd 16(%r9), %xmm8     # vy
    vmulsd %xmm7, %xmm8, %xmm10
    vmovsd 24(%r9), %xmm8     # vz
    vmulsd %xmm7, %xmm8, %xmm11
    vmovsd 32(%r9), %xmm8     # ENER
    vmulsd %xmm7, %xmm8, %xmm12

    vmovsd %xmm7, 0(%rsp)
    vmovsd %xmm9, 8(%rsp)
    vmovsd %xmm10, 16(%rsp)
    vmovsd %xmm11, 24(%rsp)
    vmovsd %xmm12, 32(%rsp)

    # Load b[]
    vmovsd 0(%r10), %xmm7
    vmovsd 8(%r10), %xmm8
    vmulsd %xmm7, %xmm8, %xmm9
    vmovsd 16(%r10), %xmm8
    vmulsd %xmm7, %xmm8, %xmm10
    vmovsd 24(%r10), %xmm8
    vmulsd %xmm7, %xmm8, %xmm11
    vmovsd 32(%r10), %xmm8
    vmulsd %xmm7, %xmm8, %xmm12

    vmovsd %xmm7, 40(%rsp)
    vmovsd %xmm9, 48(%rsp)
    vmovsd %xmm10, 56(%rsp)
    vmovsd %xmm11, 64(%rsp)
    vmovsd %xmm12, 72(%rsp)

    vmovsd -64(%rbp), %xmm0   # r

    xorl %ebx, %ebx
.Lvloop:
    vmovsd (%rsp,%rbx,8), %xmm7      # u0[v]
    vmovsd 40(%rsp,%rbx,8), %xmm8    # us[v]
    vmovsd (%r13,%rbx,8), %xmm9      # fr[v]
    vmovsd (%r12,%rbx,8), %xmm10     # fl[v]
    vsubsd %xmm10, %xmm9, %xmm9
    vmulsd %xmm0, %xmm9, %xmm9
    vxorpd %xmm15, %xmm15, %xmm15
    vsubsd %xmm9, %xmm15, %xmm9

    vmovsd -40(%rbp), %xmm11
    vmulsd %xmm11, %xmm9, %xmm9

    vmovsd -24(%rbp), %xmm11
    vmulsd %xmm11, %xmm7, %xmm7
    vmovsd -32(%rbp), %xmm11
    vmulsd %xmm11, %xmm8, %xmm8
    vaddsd %xmm8, %xmm7, %xmm7
    vaddsd %xmm9, %xmm7, %xmm7
    vmovsd %xmm7, (%rsp,%rbx,8)

    incq %rbx
    cmpq $5, %rbx
    jl .Lvloop

    vmovsd 0(%rsp), %xmm0
    vmovsd -48(%rbp), %xmm1
    vucomisd %xmm1, %xmm0
    ja .Ldens_ok
    vmovapd %xmm1, %xmm0
.Ldens_ok:
    vmovsd %xmm0, 0(%r10)

    vmovsd 8(%rsp), %xmm1
    vdivsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, 8(%r10)

    vmovsd 16(%rsp), %xmm2
    vdivsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, 16(%r10)

    vmovsd 24(%rsp), %xmm3
    vdivsd %xmm0, %xmm3, %xmm3
    vmovsd %xmm3, 24(%r10)

    vmovsd 32(%rsp), %xmm4
    vdivsd %xmm0, %xmm4, %xmm4
    vmovsd -56(%rbp), %xmm5
    vucomisd %xmm5, %xmm4
    ja .Le_ok
    vmovapd %xmm5, %xmm4
.Le_ok:
    vmovsd %xmm4, 32(%r10)

    vmovsd 8(%r10), %xmm6
    vmulsd %xmm6, %xmm6, %xmm6
    vmovsd 16(%r10), %xmm7
    vmulsd %xmm7, %xmm7, %xmm7
    vaddsd %xmm7, %xmm6, %xmm6
    vmovsd 24(%r10), %xmm7
    vmulsd %xmm7, %xmm7, %xmm7
    vaddsd %xmm7, %xmm6, %xmm6
    vmulsd .Lhalf(%rip), %xmm6, %xmm6
    vsubsd %xmm6, %xmm4, %xmm6

    vmovsd -56(%rbp), %xmm7
    vucomisd %xmm7, %xmm6
    ja .Lei_ok
    vmovapd %xmm7, %xmm6
.Lei_ok:
    vmovsd %xmm6, 40(%r10)

    incq %rax
    cmpq %rdi, %rax
    jl .Lloop

.Lend:
    addq $200, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.Lhalf: .double 0.5
    .size spark_rkupdate, .-spark_rkupdate
