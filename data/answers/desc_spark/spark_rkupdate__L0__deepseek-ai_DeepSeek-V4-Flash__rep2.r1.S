    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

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
    # rdi = n, rsi = s0, rdx = s, rcx = flux
    # xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3, xmm5 = smalldens, xmm6 = smalle

    # Store scalars
    movsd   %xmm0, -8(%rbp)     # dt
    movsd   %xmm1, -16(%rbp)    # dx
    movsd   %xmm2, -24(%rbp)    # c1
    movsd   %xmm3, -32(%rbp)    # c2
    movsd   %xmm4, -40(%rbp)    # c3
    movsd   %xmm5, -48(%rbp)    # smalldens
    movsd   %xmm6, -56(%rbp)    # smalle

    # r = dt / dx
    movsd   -8(%rbp), %xmm0
    divsd   -16(%rbp), %xmm0
    movsd   %xmm0, -64(%rbp)    # r

    # Save pointer arguments in callee-saved registers
    movq    %rdi, %r14          # n
    movq    %rsi, %r12          # s0
    movq    %rdx, %r13          # s
    movq    %rcx, %r15          # flux

    xorl    %ebx, %ebx          # i = 0
    testq   %r14, %r14
    jle     .Lexit

.Lloop:
    # rbx = i
    movq    %rbx, %rax
    imulq   $6, %rax            # i*6
    leaq    (%r12,%rax,8), %r8  # a = s0 + 6*i*8
    leaq    (%r13,%rax,8), %r9  # b = s + 6*i*8

    movq    %rbx, %rax
    imulq   $5, %rax            # i*5
    leaq    (%r15,%rax,8), %r10 # fl = flux + 5*i*8
    leaq    40(%r10), %r11     # fr = flux + 5*(i+1)*8

    # Load s0 values and compute u0
    # u0[0] = rho
    # u0[1] = rho*vx, u0[2] = rho*vy, u0[3] = rho*vz, u0[4] = rho*E
    movsd   0(%r8), %xmm0       # rho
    movsd   8(%r8), %xmm1       # vx
    mulsd   %xmm0, %xmm1        # rho*vx
    movsd   16(%r8), %xmm2      # vy
    mulsd   %xmm0, %xmm2        # rho*vy
    movsd   24(%r8), %xmm3      # vz
    mulsd   %xmm0, %xmm3        # rho*vz
    movsd   32(%r8), %xmm4      # E
    mulsd   %xmm0, %xmm4        # rho*E

    # store u0[0..4] to stack
    movsd   %xmm0, -72(%rbp)
    movsd   %xmm1, -80(%rbp)
    movsd   %xmm2, -88(%rbp)
    movsd   %xmm3, -96(%rbp)
    movsd   %xmm4, -104(%rbp)

    # Load s values and compute us
    movsd   0(%r9), %xmm0       # rho
    movsd   8(%r9), %xmm1       # vx
    mulsd   %xmm0, %xmm1        # rho*vx
    movsd   16(%r9), %xmm2      # vy
    mulsd   %xmm0, %xmm2        # rho*vy
    movsd   24(%r9), %xmm3      # vz
    mulsd   %xmm0, %xmm3        # rho*vz
    movsd   32(%r9), %xmm4      # E
    mulsd   %xmm0, %xmm4        # rho*E

    # store us[0..4] to stack
    movsd   %xmm0, -112(%rbp)
    movsd   %xmm1, -120(%rbp)
    movsd   %xmm2, -128(%rbp)
    movsd   %xmm3, -136(%rbp)
    movsd   %xmm4, -144(%rbp)

    # Load c1, c2, c3, r
    movsd   -24(%rbp), %xmm10   # c1
    movsd   -32(%rbp), %xmm11   # c2
    movsd   -40(%rbp), %xmm12   # c3
    movsd   -64(%rbp), %xmm13   # r

    # Process v = 0..4
    # v=0
    movsd   -72(%rbp), %xmm0
    mulsd   %xmm10, %xmm0       # c1*u0[0]
    movsd   -112(%rbp), %xmm1
    mulsd   %xmm11, %xmm1       # c2*us[0]
    addsd   %xmm1, %xmm0
    movsd   0(%r11), %xmm1
    subsd   0(%r10), %xmm1      # fr[0]-fl[0]
    mulsd   %xmm13, %xmm1       # r*(fr[0]-fl[0])
    mulsd   %xmm12, %xmm1       # c3*r*(...)
    subsd   %xmm1, %xmm0        # u[0] = c1*u0[0] + c2*us[0] - c3*r*(fr[0]-fl[0])
    movsd   %xmm0, -152(%rbp)

    # v=1
    movsd   -80(%rbp), %xmm0
    mulsd   %xmm10, %xmm0
    movsd   -120(%rbp), %xmm1
    mulsd   %xmm11, %xmm1
    addsd   %xmm1, %xmm0
    movsd   8(%r11), %xmm1
    subsd   8(%r10), %xmm1
    mulsd   %xmm13, %xmm1
    mulsd   %xmm12, %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, -160(%rbp)

    # v=2
    movsd   -88(%rbp), %xmm0
    mulsd   %xmm10, %xmm0
    movsd   -128(%rbp), %xmm1
    mulsd   %xmm11, %xmm1
    addsd   %xmm1, %xmm0
    movsd   16(%r11), %xmm1
    subsd   16(%r10), %xmm1
    mulsd   %xmm13, %xmm1
    mulsd   %xmm12, %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, -168(%rbp)

    # v=3
    movsd   -96(%rbp), %xmm0
    mulsd   %xmm10, %xmm0
    movsd   -136(%rbp), %xmm1
    mulsd   %xmm11, %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%r11), %xmm1
    subsd   24(%r10), %xmm1
    mulsd   %xmm13, %xmm1
    mulsd   %xmm12, %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, -176(%rbp)

    # v=4
    movsd   -104(%rbp), %xmm0
    mulsd   %xmm10, %xmm0
    movsd   -144(%rbp), %xmm1
    mulsd   %xmm11, %xmm1
    addsd   %xmm1, %xmm0
    movsd   32(%r11), %xmm1
    subsd   32(%r10), %xmm1
    mulsd   %xmm13, %xmm1
    mulsd   %xmm12, %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, -184(%rbp)

    # Now compute outputs
    movsd   -152(%rbp), %xmm0   # u[0] = rho
    movsd   -48(%rbp), %xmm14   # smalldens
    ucomisd %xmm0, %xmm14
    ja      .Lrho_small
    movapd  %xmm0, %xmm15
    jmp     .Lrho_done
.Lrho_small:
    movapd  %xmm14, %xmm15
.Lrho_done:
    # xmm15 = rho

    # vx = u[1]/rho
    movsd   -160(%rbp), %xmm0
    divsd   %xmm15, %xmm0
    movsd   %xmm0, -192(%rbp)   # vx

    # vy = u[2]/rho
    movsd   -168(%rbp), %xmm0
    divsd   %xmm15, %xmm0
    movsd   %xmm0, -200(%rbp)   # vy

    # vz = u[3]/rho
    movsd   -176(%rbp), %xmm0
    divsd   %xmm15, %xmm0
    movsd   %xmm0, %xmm5        # vz in xmm5

    # e = u[4]/rho
    movsd   -184(%rbp), %xmm0
    divsd   %xmm15, %xmm0
    movsd   -56(%rbp), %xmm14   # smalle
    ucomisd %xmm0, %xmm14
    ja      .Le_small
    movapd  %xmm0, %xmm6        # e
    jmp     .Le_done
.Le_small:
    movapd  %xmm14, %xmm6       # e = smalle
.Le_done:

    # ei = e - 0.5*(vx^2 + vy^2 + vz^2)
    movsd   -192(%rbp), %xmm0
    mulsd   %xmm0, %xmm0        # vx^2
    movsd   -200(%rbp), %xmm1
    mulsd   %xmm1, %xmm1        # vy^2
    addsd   %xmm1, %xmm0
    mulsd   %xmm5, %xmm5        # vz^2
    addsd   %xmm5, %xmm0
    mulsd   .Lhalf(%rip), %xmm0 # 0.5*(...)
    movapd  %xmm6, %xmm4
    subsd   %xmm0, %xmm4        # ei = e - 0.5*(...)

    # ei = max(ei, smalle)
    movsd   -56(%rbp), %xmm14
    ucomisd %xmm4, %xmm14
    ja      .Lei_small
    jmp     .Lei_done
.Lei_small:
    movapd  %xmm14, %xmm4
.Lei_done:

    # Store to b
    movsd   %xmm15, 0(%r9)      # density
    movsd   -192(%rbp), %xmm0
    movsd   %xmm0, 8(%r9)       # vx
    movsd   -200(%rbp), %xmm0
    movsd   %xmm0, 16(%r9)      # vy
    movsd   %xmm5, 24(%r9)      # vz
    movsd   %xmm6, 32(%r9)      # energy
    movsd   %xmm4, 40(%r9)      # internal energy

    incq    %rbx
    cmpq    %r14, %rbx
    jl      .Lloop

.Lexit:
    addq    $200, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.Lhalf: .double 0.5

.size spark_rkupdate, .-spark_rkupdate
