    .file   "spark_rkupdate.s"
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function
    .section .text

# 0.5 as double: 0x3FE0000000000000
    .section .rodata
    .align 8
.Lhalf:
    .quad   0x3FE0000000000000

    .section .text

spark_rkupdate:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $320, %rsp
    andq    $-16, %rsp

    # Save floating point arguments to stack
    movsd   %xmm0,  0(%rsp)   # dt
    movsd   %xmm1,  8(%rsp)   # dx
    movsd   %xmm2, 16(%rsp)   # c1
    movsd   %xmm3, 24(%rsp)   # c2
    movsd   %xmm4, 32(%rsp)   # c3
    movsd   %xmm5, 40(%rsp)   # smalldens
    movsd   %xmm6, 48(%rsp)   # smalle

    # Compute factor = c3 * (-dt/dx) = -c3 * dt / dx
    movsd   0(%rsp), %xmm0    # dt
    divsd   8(%rsp), %xmm0    # dt/dx
    movsd   32(%rsp), %xmm1   # c3
    mulsd   %xmm0, %xmm1      # c3 * dt/dx
    # Now negate xmm1: result = 0 - xmm1
    xorpd   %xmm0, %xmm0
    subsd   %xmm1, %xmm0      # 0 - c3*dt/dx = -c3*dt/dx
    movsd   %xmm0, 56(%rsp)   # store factor

    # Check n
    testq   %rdi, %rdi
    je      .Ldone
    xorl    %ebx, %ebx

.Lloop:
    # Compute offsets: i*48 and i*40
    # s0 and s offset = rbx * 48
    # flux[i] offset = rbx * 40
    # flux[i+1] offset = rbx * 40 + 40

    # Compute rbx*48:
    #   rbx*48 = rbx*32 + rbx*16
    #   rbx*32 = (rbx << 5)
    #   rbx*16 = (rbx << 4)
    # Using lea with valid scale factors:
    #   rbx*8: lea (rbx, rbx), r12 -> r12 = rbx*2, then r12 = rbx*4, etc.
    #   Actually let's compute step by step:
    #   r12 = rbx * 2  (lea (rbx, rbx))
    #   r13 = rbx * 4  (lea (rbx, rbx, 3)) - wait, scale 3 not allowed
    #   
    #   Let me use:
    #   rbx*48 = rbx * 16 * 3
    #   rbx*16: lea (rbx, rbx, 1), r12 -> r12 = rbx*2; lea (r12, r12, 1), r12 -> r12 = rbx*4; lea (r12, r12, 1), r12 -> r12 = rbx*8; lea (r12, r12, 1), r12 -> r12 = rbx*16
    #   rbx*32: lea (r12, r12, 1), r13 -> r13 = rbx*32
    #   rbx*48: lea (r12, r13), r12 -> r12 = rbx*48
    
    # rbx*2
    leaq    (%rbx,%rbx), %r12        # r12 = rbx*2
    # rbx*4
    leaq    (%r12,%r12), %r12        # r12 = rbx*4
    # rbx*8
    leaq    (%r12,%r12), %r12        # r12 = rbx*8
    # rbx*16
    leaq    (%r12,%r12), %r12        # r12 = rbx*16
    # rbx*32
    leaq    (%r12,%r12), %r13        # r13 = rbx*32
    # rbx*48 = rbx*32 + rbx*16
    leaq    (%r13,%r12), %r12        # r12 = rbx*48

    # Compute rbx*40:
    #   rbx*40 = rbx*32 + rbx*8
    #   We have rbx*8... but r12 was overwritten. Let's recompute or save.
    #   Let me recompute rbx*8 separately or use another approach.
    #   Actually, let's compute rbx*40 as rbx*8 * 5, or rbx*32 + rbx*8.
    #   rbx*8: lea (rbx, rbx), r13; lea (r13, r13), r13; lea (r13, r13), r13 -> rbx*8
    #   Wait, that's too many. Let me just recompute.
    
    # Recompute rbx*8 for flux offset
    leaq    (%rbx,%rbx), %r13        # r13 = rbx*2
    leaq    (%r13,%r13), %r13        # r13 = rbx*4
    leaq    (%r13,%r13), %r13        # r13 = rbx*8
    # rbx*32 for flux: 
    leaq    (%r13,%r13), %r14        # r14 = rbx*16
    leaq    (%r14,%r14), %r14        # r14 = rbx*32
    # rbx*40 = rbx*32 + rbx*8
    leaq    (%r14,%r13), %r13        # r13 = rbx*40

    # Now: r12 = rbx*48, r13 = rbx*40
    # Compute pointers
    leaq    (%rsi,%r12), %r14     # r14 = s0 + rbx*48
    leaq    (%rdx,%r12), %r15     # r15 = s + rbx*48
    leaq    (%rcx,%r13), %r12     # r12 = flux + rbx*40 = flux[i]
    leaq    40(%r12), %r13        # r13 = flux + rbx*40 + 40 = flux[i+1]

    # Load s0[i]: rho0, vx0, vy0, vz0, E0
    movsd   (%r14), %xmm0          # rho0
    movsd   8(%r14), %xmm1         # vx0
    movsd   16(%r14), %xmm2        # vy0
    movsd   24(%r14), %xmm3        # vz0
    movsd   32(%r14), %xmm4        # E0

    # Load s[i]: rho, vx, vy, vz, E
    movsd   (%r15), %xmm5          # rho
    movsd   8(%r15), %xmm6         # vx
    movsd   16(%r15), %xmm7        # vy
    movsd   24(%r15), %xmm8        # vz
    movsd   32(%r15), %xmm9        # E

    # Compute U0 components and store to stack
    # U0[0] = rho0
    movsd   %xmm0, 64(%rsp)
    # U0[1] = rho0*vx0
    movsd   %xmm0, %xmm10
    mulsd   %xmm1, %xmm10
    movsd   %xmm10, 72(%rsp)
    # U0[2] = rho0*vy0
    movsd   %xmm0, %xmm10
    mulsd   %xmm2, %xmm10
    movsd   %xmm10, 80(%rsp)
    # U0[3] = rho0*vz0
    movsd   %xmm0, %xmm10
    mulsd   %xmm3, %xmm10
    movsd   %xmm10, 88(%rsp)
    # U0[4] = rho0*E0
    movsd   %xmm0, %xmm10
    mulsd   %xmm4, %xmm10
    movsd   %xmm10, 96(%rsp)

    # Compute Us components and store to stack
    # Us[0] = rho
    movsd   %xmm5, 104(%rsp)
    # Us[1] = rho*vx
    movsd   %xmm5, %xmm10
    mulsd   %xmm6, %xmm10
    movsd   %xmm10, 112(%rsp)
    # Us[2] = rho*vy
    movsd   %xmm5, %xmm10
    mulsd   %xmm7, %xmm10
    movsd   %xmm10, 120(%rsp)
    # Us[3] = rho*vz
    movsd   %xmm5, %xmm10
    mulsd   %xmm8, %xmm10
    movsd   %xmm10, 128(%rsp)
    # Us[4] = rho*E
    movsd   %xmm5, %xmm10
    mulsd   %xmm9, %xmm10
    movsd   %xmm10, 136(%rsp)

    # Load c1, c2, factor
    movsd   16(%rsp), %xmm10       # c1
    movsd   24(%rsp), %xmm11       # c2
    movsd   56(%rsp), %xmm12       # factor

    # Compute W[0] = c1*U0[0] + c2*Us[0] + factor*(flux[i+1][0] - flux[i][0])
    movsd   64(%rsp), %xmm0        # U0[0]
    mulsd   %xmm10, %xmm0          # c1*U0[0]
    movsd   104(%rsp), %xmm1       # Us[0]
    mulsd   %xmm11, %xmm1          # c2*Us[0]
    addsd   %xmm0, %xmm1           # c1*U0[0] + c2*Us[0]
    movsd   0(%r13), %xmm2         # flux[i+1][0]
    movsd   0(%r12), %xmm3         # flux[i][0]
    subsd   %xmm3, %xmm2           # flux[i+1][0] - flux[i][0]
    mulsd   %xmm12, %xmm2          # factor * diff
    addsd   %xmm2, %xmm1           # W[0]
    movsd   40(%rsp), %xmm2        # smalldens
    maxsd   %xmm2, %xmm1           # rho' = max(W[0], smalldens)
    movsd   %xmm1, 144(%rsp)       # store rho'

    # Compute W[1]/rho' = vx'
    movsd   72(%rsp), %xmm0        # U0[1]
    mulsd   %xmm10, %xmm0          # c1*U0[1]
    movsd   112(%rsp), %xmm1       # Us[1]
    mulsd   %xmm11, %xmm1          # c2*Us[1]
    addsd   %xmm0, %xmm1
    movsd   8(%r13), %xmm2
    movsd   8(%r12), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm12, %xmm2
    addsd   %xmm2, %xmm1
    divsd   144(%rsp), %xmm1       # vx'
    movsd   %xmm1, 152(%rsp)       # store vx'

    # Compute W[2]/rho' = vy'
    movsd   80(%rsp), %xmm0        # U0[2]
    mulsd   %xmm10, %xmm0
    movsd   120(%rsp), %xmm1
    mulsd   %xmm11, %xmm1
    addsd   %xmm0, %xmm1
    movsd   16(%r13), %xmm2
    movsd   16(%r12), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm12, %xmm2
    addsd   %xmm2, %xmm1
    divsd   144(%rsp), %xmm1       # vy'
    movsd   %xmm1, 160(%rsp)       # store vy'

    # Compute W[3]/rho' = vz'
    movsd   88(%rsp), %xmm0        # U0[3]
    mulsd   %xmm10, %xmm0
    movsd   128(%rsp), %xmm1
    mulsd   %xmm11, %xmm1
    addsd   %xmm0, %xmm1
    movsd   24(%r13), %xmm2
    movsd   24(%r12), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm12, %xmm2
    addsd   %xmm2, %xmm1
    divsd   144(%rsp), %xmm1       # vz'
    movsd   %xmm1, 168(%rsp)       # store vz'

    # Compute W[4]/rho' then max with smalle = E'
    movsd   96(%rsp), %xmm0        # U0[4]
    mulsd   %xmm10, %xmm0
    movsd   136(%rsp), %xmm1
    mulsd   %xmm11, %xmm1
    addsd   %xmm0, %xmm1
    movsd   32(%r13), %xmm2
    movsd   32(%r12), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm12, %xmm2
    addsd   %xmm2, %xmm1
    divsd   144(%rsp), %xmm1       # W[4]/rho'
    movsd   48(%rsp), %xmm2        # smalle
    maxsd   %xmm2, %xmm1           # E' = max(W[4]/rho', smalle)
    movsd   %xmm1, 176(%rsp)       # store E'

    # Compute e' = max(E' - 0.5*(vx'^2+vy'^2+vz'^2), smalle)
    movsd   152(%rsp), %xmm0       # vx'
    movsd   160(%rsp), %xmm1       # vy'
    movsd   168(%rsp), %xmm2       # vz'

    # vx'^2
    movsd   %xmm0, %xmm3
    mulsd   %xmm0, %xmm3
    # vy'^2
    movsd   %xmm1, %xmm4
    mulsd   %xmm1, %xmm4
    # vz'^2
    movsd   %xmm2, %xmm5
    mulsd   %xmm2, %xmm5

    # sum = vx'^2 + vy'^2 + vz'^2
    addsd   %xmm4, %xmm3
    addsd   %xmm5, %xmm3
    # 0.5 * sum
    movsd   .Lhalf(%rip), %xmm6
    mulsd   %xmm3, %xmm6

    # E' - 0.5*KE
    movsd   176(%rsp), %xmm7       # E'
    subsd   %xmm6, %xmm7           # E' - 0.5*(vx'^2+vy'^2+vz'^2)

    # e' = max(result, smalle)
    movsd   48(%rsp), %xmm8
    maxsd   %xmm8, %xmm7
    movsd   %xmm7, 184(%rsp)       # store e'

    # Store results to s[i] (r15 = s + rbx*48)
    movsd   144(%rsp), (%r15)      # rho'
    movsd   152(%rsp), 8(%r15)     # vx'
    movsd   160(%rsp), 16(%r15)    # vy'
    movsd   168(%rsp), 24(%r15)    # vz'
    movsd   176(%rsp), 32(%r15)    # E'
    movsd   184(%rsp), 40(%r15)    # e'

    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .Lloop

.Ldone:
    addq    $320, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   spark_rkupdate, .-spark_rkupdate
    .section .note.GNU-stack, "", @progbits
