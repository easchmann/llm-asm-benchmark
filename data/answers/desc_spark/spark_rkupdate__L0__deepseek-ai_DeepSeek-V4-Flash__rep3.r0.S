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

    # Load all scalar constants into regular regs for quick access
    vmovsd  %xmm2, -8(%rsp)       # store c1
    vmovsd  %xmm3, -16(%rsp)      # store c2
    vmovsd  %xmm4, -24(%rsp)      # store c3
    vmovsd  %xmm5, -32(%rsp)      # store smalldens
    vmovsd  %xmm6, -40(%rsp)      # store smalle
    vmovsd  %xmm0, -48(%rsp)      # store r

    # Load constants to regular registers for index arithmetic (offsets)
    movq    %rdi, %r15            # r15 = n
    xorl    %ebx, %ebx            # loop index i = 0 (use 32-bit, but extend to 64 later)

.Lloop:
    cmp     %r15, %rbx
    jge     .Ldone

    # Compute pointers
    # cell offset = 6*i, each double = 8 bytes => 48*i bytes
    movq    %rbx, %rax            # rax = i
    imulq   $48, %rax, %rax       # rax = i*48
    movq    %rax, %r10            # keep offset in r10

    # a = s0 + offset
    leaq    (%rsi,%r10), %r8      # r8 = a
    # b = s + offset
    leaq    (%rdx,%r10), %r9      # r9 = b

    # fl = flux + 5*i*8 = flux + i*40
    movq    %rbx, %rax
    imulq   $40, %rax, %rax       # rax = i*40
    leaq    (%rcx,%rax), %r11     # r11 = fl
    # fr = flux + 5*(i+1)*8 = fl + 40
    leaq    40(%r11), %r12        # r12 = fr

    # Load u0[0..4] (from a)
    vmovsd  0(%r8),  %xmm7        # a[0] = density
    vmovsd  8(%r8),  %xmm8        # a[1] = VELX
    vmovsd  16(%r8), %xmm9        # a[2] = VELY
    vmovsd  24(%r8), %xmm10       # a[3] = VELZ
    vmovsd  32(%r8), %xmm11       # a[4] = ENER

    # u0[1] = a[0]*a[1]
    vmulsd  %xmm7, %xmm8, %xmm12
    vmovsd  %xmm12, -56(%rsp)     # store u0[1]
    # u0[2] = a[0]*a[2]
    vmulsd  %xmm7, %xmm9, %xmm13
    vmovsd  %xmm13, -64(%rsp)     # store u0[2]
    # u0[3] = a[0]*a[3]
    vmulsd  %xmm7, %xmm10, %xmm14
    vmovsd  %xmm14, -72(%rsp)     # store u0[3]
    # u0[4] = a[0]*a[4]
    vmulsd  %xmm7, %xmm11, %xmm15
    vmovsd  %xmm15, -80(%rsp)     # store u0[4]
    # store u0[0] = a[0]
    vmovsd  %xmm7, -88(%rsp)      # store u0[0]

    # Load us[0..4] (from b)
    vmovsd  0(%r9),  %xmm7        # b[0] = density
    vmovsd  8(%r9),  %xmm8        # b[1] = VELX
    vmovsd  16(%r9), %xmm9        # b[2] = VELY
    vmovsd  24(%r9), %xmm10       # b[3] = VELZ
    vmovsd  32(%r9), %xmm11       # b[4] = ENER

    # us[1] = b[0]*b[1]
    vmulsd  %xmm7, %xmm8, %xmm12
    vmovsd  %xmm12, -96(%rsp)
    # us[2] = b[0]*b[2]
    vmulsd  %xmm7, %xmm9, %xmm13
    vmovsd  %xmm13, -104(%rsp)
    # us[3] = b[0]*b[3]
    vmulsd  %xmm7, %xmm10, %xmm14
    vmovsd  %xmm14, -112(%rsp)
    # us[4] = b[0]*b[4]
    vmulsd  %xmm7, %xmm11, %xmm15
    vmovsd  %xmm15, -120(%rsp)
    # store us[0] = b[0]
    vmovsd  %xmm7, -128(%rsp)

    # Loop over v = 0..4
    xorl    %eax, %eax            # v counter

.Lvec:
    # Compute r*(fr[v]-fl[v])
    vmovsd  (%r11,%rax,8), %xmm1  # fl[v]
    vmovsd  (%r12,%rax,8), %xmm2  # fr[v]
    vsubsd  %xmm1, %xmm2, %xmm0   # fr-fl
    vmulsd  -48(%rsp), %xmm0, %xmm0  # r*(fr-fl)
    vxorpd  %xmm3, %xmm3, %xmm3
    vsubsd  %xmm0, %xmm3, %xmm0   # -r*(fr-fl)

    # Load u0[v] and us[v]
    leaq    -88(%rsp), %r13
    vmovsd  (%r13,%rax,8), %xmm1  # u0[v]
    leaq    -128(%rsp), %r14
    vmovsd  (%r14,%rax,8), %xmm2  # us[v]

    # c1*u0 + c2*us + c3*(-...)
    vmulsd  -8(%rsp), %xmm1, %xmm1
    vmulsd  -16(%rsp), %xmm2, %xmm2
    vmulsd  -24(%rsp), %xmm0, %xmm0
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0   # u[v]

    # Store u[v] to stack
    leaq    -136(%rsp), %r13
    vmovsd  %xmm0, (%r13,%rax,8)

    incq    %rax
    cmpq    $5, %rax
    jne     .Lvec

    # rho = max(u[0], smalldens)
    vmovsd  -136(%rsp), %xmm0
    vmovsd  -32(%rsp), %xmm1
    vmaxsd  %xmm1, %xmm0, %xmm0   # rho

    # vx = u[1]/rho
    vmovsd  -128(%rsp), %xmm1
    vdivsd  %xmm0, %xmm1, %xmm1   # vx
    # vy = u[2]/rho
    vmovsd  -120(%rsp), %xmm2
    vdivsd  %xmm0, %xmm2, %xmm2   # vy
    # vz = u[3]/rho
    vmovsd  -112(%rsp), %xmm3
    vdivsd  %xmm0, %xmm3, %xmm3   # vz
    # e = u[4]/rho
    vmovsd  -104(%rsp), %xmm4
    vdivsd  %xmm0, %xmm4, %xmm4   # e

    # e = max(e, smalle)
    vmovsd  -40(%rsp), %xmm5
    vmaxsd  %xmm5, %xmm4, %xmm4

    # ei = e - 0.5*(vx^2+vy^2+vz^2)
    vmulsd  %xmm1, %xmm1, %xmm6   # vx^2
    vmulsd  %xmm2, %xmm2, %xmm7   # vy^2
    vmulsd  %xmm3, %xmm3, %xmm8   # vz^2
    vaddsd  %xmm7, %xmm6, %xmm6
    vaddsd  %xmm8, %xmm6, %xmm6   # sum squares
    vmulsd  .Lhalf(%rip), %xmm6, %xmm6
    vsubsd  %xmm6, %xmm4, %xmm6   # ei

    # ei = max(ei, smalle)
    vmaxsd  %xmm5, %xmm6, %xmm6

    # Store results to b
    vmovsd  %xmm0, 0(%r9)         # b[0] = rho
    vmovsd  %xmm1, 8(%r9)         # b[1] = vx
    vmovsd  %xmm2, 16(%r9)        # b[2] = vy
    vmovsd  %xmm3, 24(%r9)        # b[3] = vz
    vmovsd  %xmm4, 32(%r9)        # b[4] = e
    vmovsd  %xmm6, 40(%r9)        # b[5] = ei

    incq    %rbx
    jmp     .Lloop

.Ldone:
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
.size spark_rkupdate, .-spark_rkupdate
