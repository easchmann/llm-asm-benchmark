.globl spark_rkupdate
.type spark_rkupdate, @function

.text
spark_rkupdate:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $200, %rsp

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

    # Compute r = dt / dx
    divsd   %xmm1, %xmm0          # xmm0 = dt/dx

    # Store scalar constants
    vmovsd  %xmm2, 0(%rsp)        # c1
    vmovsd  %xmm3, 8(%rsp)        # c2
    vmovsd  %xmm4, 16(%rsp)       # c3
    vmovsd  %xmm5, 24(%rsp)       # smalldens
    vmovsd  %xmm6, 32(%rsp)       # smalle
    vmovsd  %xmm0, 40(%rsp)       # r

    movq    %rdi, %r15            # r15 = n
    xorl    %ebx, %ebx            # i = 0

.Lloop:
    cmp     %r15, %rbx
    jge     .Ldone

    # Compute cell offset = i * 48
    movq    %rbx, %rax
    imulq   $48, %rax, %rax
    movq    %rax, %r10

    # a = s0 + offset
    leaq    (%rsi,%r10), %r8
    # b = s + offset
    leaq    (%rdx,%r10), %r9

    # fl = flux + i*40
    movq    %rbx, %rax
    imulq   $40, %rax, %rax
    leaq    (%rcx,%rax), %r11
    # fr = fl + 40
    leaq    40(%r11), %r12

    # Compute u0[v] and us[v] and store on stack at 48(%rsp) and 88(%rsp)
    # u0[0] = a[0] = density
    vmovsd  0(%r8), %xmm7
    vmovsd  %xmm7, 48(%rsp)
    # us[0] = b[0]
    vmovsd  0(%r9), %xmm7
    vmovsd  %xmm7, 88(%rsp)

    # u0[1] = a[0]*a[1]
    vmovsd  0(%r8), %xmm0
    vmovsd  8(%r8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm2
    vmovsd  %xmm2, 56(%rsp)
    # us[1] = b[0]*b[1]
    vmovsd  0(%r9), %xmm0
    vmovsd  8(%r9), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm2
    vmovsd  %xmm2, 96(%rsp)

    # u0[2] = a[0]*a[2]
    vmovsd  0(%r8), %xmm0
    vmovsd  16(%r8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm2
    vmovsd  %xmm2, 64(%rsp)
    # us[2] = b[0]*b[2]
    vmovsd  0(%r9), %xmm0
    vmovsd  16(%r9), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm2
    vmovsd  %xmm2, 104(%rsp)

    # u0[3] = a[0]*a[3]
    vmovsd  0(%r8), %xmm0
    vmovsd  24(%r8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm2
    vmovsd  %xmm2, 72(%rsp)
    # us[3] = b[0]*b[3]
    vmovsd  0(%r9), %xmm0
    vmovsd  24(%r9), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm2
    vmovsd  %xmm2, 112(%rsp)

    # u0[4] = a[0]*a[4]
    vmovsd  0(%r8), %xmm0
    vmovsd  32(%r8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm2
    vmovsd  %xmm2, 80(%rsp)
    # us[4] = b[0]*b[4]
    vmovsd  0(%r9), %xmm0
    vmovsd  32(%r9), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm2
    vmovsd  %xmm2, 120(%rsp)

    # Compute u[v] = c1*u0 + c2*us + c3*(-r*(fr-fl))
    # Store result in 128(%rsp) onwards
    xorl    %eax, %eax            # v = 0
.Lvec:
    # fl[v], fr[v]
    vmovsd  (%r11,%rax,8), %xmm0  # fl[v]
    vmovsd  (%r12,%rax,8), %xmm1  # fr[v]
    vsubsd  %xmm0, %xmm1, %xmm0   # fr-fl
    vmulsd  40(%rsp), %xmm0, %xmm0  # r*(fr-fl)
    vxorpd  %xmm1, %xmm1, %xmm1
    vsubsd  %xmm0, %xmm1, %xmm0   # -r*(fr-fl)

    # load u0[v], us[v]
    vmovsd  48(%rsp,%rax,8), %xmm1  # u0[v]
    vmovsd  88(%rsp,%rax,8), %xmm2  # us[v]

    # term = c1*u0
    vmulsd  0(%rsp), %xmm1, %xmm3
    # + c2*us
    vmulsd  8(%rsp), %xmm2, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    # + c3*(-r*(fr-fl))
    vmulsd  16(%rsp), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm3, %xmm3

    vmovsd  %xmm3, 128(%rsp,%rax,8)

    incq    %rax
    cmpq    $5, %rax
    jne     .Lvec

    # rho = max(u[0], smalldens)
    vmovsd  128(%rsp), %xmm0
    vmovsd  24(%rsp), %xmm1
    vmaxsd  %xmm1, %xmm0, %xmm0

    # vx = u[1]/rho
    vmovsd  136(%rsp), %xmm1
    vdivsd  %xmm0, %xmm1, %xmm1
    # vy = u[2]/rho
    vmovsd  144(%rsp), %xmm2
    vdivsd  %xmm0, %xmm2, %xmm2
    # vz = u[3]/rho
    vmovsd  152(%rsp), %xmm3
    vdivsd  %xmm0, %xmm3, %xmm3
    # e = u[4]/rho
    vmovsd  160(%rsp), %xmm4
    vdivsd  %xmm0, %xmm4, %xmm4

    # e = max(e, smalle)
    vmovsd  32(%rsp), %xmm5
    vmaxsd  %xmm5, %xmm4, %xmm4

    # ei = e - 0.5*(vx^2+vy^2+vz^2)
    vmulsd  %xmm1, %xmm1, %xmm6   # vx^2
    vmulsd  %xmm2, %xmm2, %xmm7   # vy^2
    vmulsd  %xmm3, %xmm3, %xmm8   # vz^2
    vaddsd  %xmm7, %xmm6, %xmm6
    vaddsd  %xmm8, %xmm6, %xmm6
    vmulsd  .Lhalf(%rip), %xmm6, %xmm6
    vsubsd  %xmm6, %xmm4, %xmm6

    # ei = max(ei, smalle)
    vmaxsd  %xmm5, %xmm6, %xmm6

    # Store results
    vmovsd  %xmm0, 0(%r9)
    vmovsd  %xmm1, 8(%r9)
    vmovsd  %xmm2, 16(%r9)
    vmovsd  %xmm3, 24(%r9)
    vmovsd  %xmm4, 32(%r9)
    vmovsd  %xmm6, 40(%r9)

    incq    %rbx
    jmp     .Lloop

.Ldone:
    addq    $200, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.Lhalf:
    .double 0.5

.text
.Lend_spark_rkupdate:
.size spark_rkupdate, .Lend_spark_rkupdate - spark_rkupdate
