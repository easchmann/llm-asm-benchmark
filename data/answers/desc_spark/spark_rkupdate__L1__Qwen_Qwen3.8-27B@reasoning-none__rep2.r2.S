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
    subq    $240, %rsp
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
    # dt/dx
    movsd   0(%rsp), %xmm0
    divsd   8(%rsp), %xmm0    # dt/dx
    # multiply by -c3
    movsd   32(%rsp), %xmm1
    mulsd   %xmm0, %xmm1      # c3 * dt/dx
    # negate
    xorpd   %xmm0, %xmm0
    addsd   %xmm1, %xmm0      # 0 + (-c3*dt/dx) = -c3*dt/dx? No, xmm1 is positive, addsd gives c3*dt/dx
    # Let me just compute -c3*dt/dx directly
    # xmm0 = dt/dx, xmm1 = c3
    # We want factor = -c3 * dt/dx
    # Let's reload
    movsd   0(%rsp), %xmm2
    divsd   8(%rsp), %xmm2    # dt/dx
    movsd   32(%rsp), %xmm3
    mulsd   %xmm2, %xmm3      # c3 * dt/dx
    # negate xmm3
    movsd   %xmm3, %xmm4
    xorpd   %xmm3, %xmm4      # -c3*dt/dx? No, xorpd with 0 gives same. Need to use 0 - x
    # Better: compute as 0 - c3*dt/dx
    movsd   32(%rsp), %xmm5
    mulsd   %xmm2, %xmm5      # c3 * dt/dx (using xmm2=dt/dx)
    movsd   %xmm5, %xmm6
    # negate by multiplying by -1.0 or using 0 - x
    # Just use: factor = c3 * (-dt/dx). Let me precompute -dt/dx
    # Actually simplest: factor = -c3 * dt / dx
    # Compute dt/dx, multiply by -c3
    # We can do: (0 - c3) * (dt/dx) or c3 * (0 - dt/dx)
    # Let's just do: negdt = -dt, then factor = c3 * negdt / dx
    movsd   0(%rsp), %xmm7
    movsd   %xmm7, %xmm0
    xorpd   %xmm7, %xmm0      # still same, need proper negation
    # Use: 0.0 - dt
    xorpd   %xmm7, %xmm7
    subsd   %xmm7, %xmm7      # 0 - 0 = 0, that's wrong
    # I'm overcomplicating. Just compute c3*dt/dx and store as negative later if needed.
    # Actually, the formula has -(dt/dx), so factor = c3 * (-(dt/dx)) = -c3*dt/dx
    # Let me just compute: factor = -(c3 * dt / dx)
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
    # r12 = s0 + i*48
    # r13 = s + i*48
    # r14 = flux + i*40
    # r15 = flux + (i+1)*40 = flux + i*40 + 40
    leaq    (%rsi,%rbx,48), %r12
    leaq    (%rdx,%rbx,48), %r13
    leaq    (%rcx,%rbx,40), %r14
    leaq    40(%rcx,%rbx,40), %r15

    # Load s0[i]: rho0, vx0, vy0, vz0, E0, e0 (ignore e0)
    movsd   (%r12), %xmm0     # rho0
    movsd   8(%r12), %xmm1    # vx0
    movsd   16(%r12), %xmm2   # vy0
    movsd   24(%r12), %xmm3   # vz0
    movsd   32(%r12), %xmm4   # E0

    # Compute U0 = (rho0, rho0*vx0, rho0*vy0, rho0*vz0, rho0*E0)
    movsd   %xmm0, %xmm5
    mulsd   %xmm1, %xmm5      # rho0*vx0
    movsd   %xmm0, %xmm6
    mulsd   %xmm2, %xmm6      # rho0*vy0
    movsd   %xmm0, %xmm7
    mulsd   %xmm3, %xmm7      # rho0*vz0
    movsd   %xmm0, %xmm8
    mulsd   %xmm4, %xmm8      # rho0*E0

    # Load s[i]: rho, vx, vy, vz, E (ignore e)
    movsd   (%r13), %xmm9     # rho
    movsd   8(%r13), %xmm0    # vx
    movsd   16(%r13), %xmm1   # vy
    movsd   24(%r13), %xmm2   # vz
    movsd   32(%r13), %xmm3   # E

    # Compute Us = (rho, rho*vx, rho*vy, rho*vz, rho*E)
    movsd   %xmm9, %xmm4
    mulsd   %xmm0, %xmm4      # rho*vx
    movsd   %xmm9, %xmm5
    movsd   %xmm1, %xmm6
    mulsd   %xmm6, %xmm5      # rho*vy -- wait, I need to be careful
    # Let me redo Us more carefully
    # Us[0] = rho = xmm9
    # Us[1] = rho * vx
    movsd   %xmm9, %xmm10
    mulsd   %xmm0, %xmm10     # rho*vx
    # Us[2] = rho * vy
    movsd   %xmm9, %xmm11
    mulsd   %xmm1, %xmm11     # rho*vy
    # Us[3] = rho * vz
    movsd   %xmm9, %xmm12
    mulsd   %xmm2, %xmm12     # rho*vz
    # Us[4] = rho * E
    movsd   %xmm9, %xmm13
    mulsd   %xmm3, %xmm13     # rho*E

    # Load constants
    movsd   16(%rsp), %xmm14  # c1
    movsd   24(%rsp), %xmm15  # c2
    movsd   56(%rsp), %xmm0   # factor = -c3*dt/dx

    # Compute W[0] = c1*U0[0] + c2*Us[0] + factor*(flux[i+1][0] - flux[i][0])
    # U0[0] = rho0 = the rho0 we loaded. Let me reload or track it.
    # I had rho0 in xmm0 initially but overwrote it. Let me reload.
    # Actually, let me restructure to keep things clean.
    # Let me redo with clearer register usage.

    # Reload what I need
    movsd   (%r12), %xmm0     # rho0
    movsd   8(%r12), %xmm1    # vx0
    movsd   16(%r12), %xmm2   # vy0
    movsd   24(%r12), %xmm3   # vz0
    movsd   32(%r12), %xmm4   # E0

    movsd   (%r13), %xmm5     # rho
    movsd   8(%r13), %xmm6    # vx
    movsd   16(%r13), %xmm7   # vy
    movsd   24(%r13), %xmm8   # vz
    movsd   32(%r13), %xmm9   # E

    # Compute U0 components
    # U0[0] = rho0 (xmm0)
    # U0[1] = rho0*vx0
    movsd   %xmm0, %xmm10
    mulsd   %xmm1, %xmm10
    # U0[2] = rho0*vy0
    movsd   %xmm0, %xmm11
    mulsd   %xmm2, %xmm11
    # U0[3] = rho0*vz0
    movsd   %xmm0, %xmm12
    mulsd   %xmm3, %xmm12
    # U0[4] = rho0*E0
    movsd   %xmm0, %xmm13
    mulsd   %xmm4, %xmm13

    # Compute Us components
    # Us[0] = rho (xmm5)
    # Us[1] = rho*vx
    movsd   %xmm5, %xmm14
    mulsd   %xmm6, %xmm14
    # Us[2] = rho*vy
    movsd   %xmm5, %xmm15
    mulsd   %xmm7, %xmm15
    # Us[3] = rho*vz
    movsd   %xmm5, %xmm0
    mulsd   %xmm8, %xmm0
    # Us[4] = rho*E
    movsd   %xmm5, %xmm1
    mulsd   %xmm9, %xmm1

    # Load c1, c2, factor
    movsd   16(%rsp), %xmm2   # c1
    movsd   24(%rsp), %xmm3   # c2
    movsd   56(%rsp), %xmm4   # factor

    # W[0] = c1*U0[0] + c2*Us[0] + factor*(flux[i+1][0] - flux[i][0])
    movsd   %xmm2, %xmm5
    mulsd   %xmm0, %xmm5      # wait, xmm0 is Us[3]. I need U0[0]=rho0 and Us[0]=rho
    # I lost track. Let me store U0 and Us to stack to avoid register pressure issues.

    # Save U0 to stack: 64(%rsp) through 96(%rsp)
    # U0[0]=rho0, U0[1]=rho0*vx0, U0[2]=rho0*vy0, U0[3]=rho0*vz0, U0[4]=rho0*E0
    movsd   %xmm0, 64(%rsp)   # U0[0] = rho0
    movsd   %xmm10, 72(%rsp)  # U0[1]
    movsd   %xmm11, 80(%rsp)  # U0[2]
    movsd   %xmm12, 88(%rsp)  # U0[3]
    movsd   %xmm13, 96(%rsp)  # U0[4]

    # Save Us to stack: 104(%rsp) through 136(%rsp)
    # Us[0]=rho, Us[1]=rho*vx, Us[2]=rho*vy, Us[3]=rho*vz, Us[4]=rho*E
    movsd   %xmm5, 104(%rsp)  # Us[0] = rho (from earlier load)
    # I need to recompute or track. Let me reload s values.
    movsd   (%r13), %xmm5
    movsd   8(%r13), %xmm6
    movsd   16(%r13), %xmm7
    movsd   24(%r13), %xmm8
    movsd   32(%r13), %xmm9

    movsd   %xmm5, 104(%rsp)  # Us[0]
    movsd   %xmm5, %xmm10
    mulsd   %xmm6, %xmm10
    movsd   %xmm10, 112(%rsp) # Us[1]
    movsd   %xmm5, %xmm11
    mulsd   %xmm7, %xmm11
    movsd   %xmm11, 120(%rsp) # Us[2]
    movsd   %xmm5, %xmm12
    mulsd   %xmm8, %xmm12
    movsd   %xmm12, 128(%rsp) # Us[3]
    movsd   %xmm5, %xmm13
    mulsd   %xmm9, %xmm13
    movsd   %xmm13, 136(%rsp) # Us[4]

    # Load c1, c2, factor
    movsd   16(%rsp), %xmm14  # c1
    movsd   24(%rsp), %xmm15  # c2
    movsd   56(%rsp), %xmm0   # factor

    # Compute W[0]
    movsd   64(%rsp), %xmm1   # U0[0]
    mulsd   %xmm14, %xmm1     # c1*U0[0]
    movsd   104(%rsp), %xmm2  # Us[0]
    mulsd   %xmm15, %xmm2     # c2*Us[0]
    addsd   %xmm1, %xmm2      # c1*U0[0] + c2*Us[0]
    movsd   0(%r14), %xmm3    # flux[i][0]
    movsd   0(%r15), %xmm4    # flux[i+1][0]
    subsd   %xmm3, %xmm4      # flux[i+1][0] - flux[i][0]
    mulsd   %xmm0, %xmm4      # factor * diff
    addsd   %xmm4, %xmm2      # W[0]
    movsd   40(%rsp), %xmm3   # smalldens
    maxsd   %xmm3, %xmm2
    movsd   %xmm2, 144(%rsp)  # store rho'

    # Compute W[1] / rho' = vx'
    movsd   72(%rsp), %xmm1   # U0[1]
    mulsd   %xmm14, %xmm1     # c1*U0[1]
    movsd   112(%rsp), %xmm2  # Us[1]
    mulsd   %xmm15, %xmm2     # c2*Us[1]
    addsd   %xmm1, %xmm2
    movsd   8(%r14), %xmm3
    movsd   8(%r15), %xmm4
    subsd   %xmm3, %xmm4
    mulsd   %xmm0, %xmm4
    addsd   %xmm4, %xmm2
    divsd   144(%rsp), %xmm2  # vx'
    movsd   %xmm2, 152(%rsp)  # store vx'

    # Compute W[2] / rho' = vy'
    movsd   80(%rsp), %xmm1   # U0[2]
    mulsd   %xmm14, %xmm1
    movsd   120(%rsp), %xmm2
    mulsd   %xmm15, %xmm2
    addsd   %xmm1, %xmm2
    movsd   16(%r14), %xmm3
    movsd   16(%r15), %xmm4
    subsd   %xmm3, %xmm4
    mulsd   %xmm0, %xmm4
    addsd   %xmm4, %xmm2
    divsd   144(%rsp), %xmm2  # vy'
    movsd   %xmm2, 160(%rsp)

    # Compute W[3] / rho' = vz'
    movsd   88(%rsp), %xmm1   # U0[3]
    mulsd   %xmm14, %xmm1
    movsd   128(%rsp), %xmm2
    mulsd   %xmm15, %xmm2
    addsd   %xmm1, %xmm2
    movsd   24(%r14), %xmm3
    movsd   24(%r15), %xmm4
    subsd   %xmm3, %xmm4
    mulsd   %xmm0, %xmm4
    addsd   %xmm4, %xmm2
    divsd   144(%rsp), %xmm2  # vz'
    movsd   %xmm2, 168(%rsp)

    # Compute W[4] / rho' = E'
    movsd   96(%rsp), %xmm1   # U0[4]
    mulsd   %xmm14, %xmm1
    movsd   136(%rsp), %xmm2
    mulsd   %xmm15, %xmm2
    addsd   %xmm1, %xmm2
    movsd   32(%r14), %xmm3
    movsd   32(%r15), %xmm4
    subsd   %xmm3, %xmm4
    mulsd   %xmm0, %xmm4
    addsd   %xmm4, %xmm2
    divsd   144(%rsp), %xmm2  # W[4]/rho'
    movsd   48(%rsp), %xmm3   # smalle
    maxsd   %xmm3, %xmm2      # E' = max(W[4]/rho', smalle)
    movsd   %xmm2, 176(%rsp)  # store E'

    # Compute e' = max(E' - 0.5*(vx'^2+vy'^2+vz'^2), smalle)
    # Load vx', vy', vz'
    movsd   152(%rsp), %xmm1  # vx'
    movsd   160(%rsp), %xmm2  # vy'
    movsd   168(%rsp), %xmm3  # vz'

    # vx'^2
    movsd   %xmm1, %xmm4
    mulsd   %xmm1, %xmm4      # vx'^2
    # vy'^2
    movsd   %xmm2, %xmm5
    mulsd   %xmm2, %xmm5      # vy'^2
    # vz'^2
    movsd   %xmm3, %xmm6
    mulsd   %xmm3, %xmm6      # vz'^2

    # sum = vx'^2 + vy'^2 + vz'^2
    addsd   %xmm5, %xmm4
    addsd   %xmm6, %xmm4
    # 0.5 * sum
    movsd   .Lhalf(%rip), %xmm7
    mulsd   %xmm4, %xmm7

    # E' - 0.5*KE
    movsd   176(%rsp), %xmm8  # E'
    subsd   %xmm7, %xmm8      # E' - 0.5*(vx'^2+vy'^2+vz'^2)

    # e' = max(result, smalle)
    movsd   48(%rsp), %xmm9
    maxsd   %xmm9, %xmm8
    movsd   %xmm8, 184(%rsp)  # store e'

    # Store results to s[i]
    movsd   144(%rsp), (%r13)    # rho'
    movsd   152(%rsp), 8(%r13)   # vx'
    movsd   160(%rsp), 16(%r13)  # vy'
    movsd   168(%rsp), 24(%r13)  # vz'
    movsd   176(%rsp), 32(%r13)  # E'
    movsd   184(%rsp), 40(%r13)  # e'

    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .Lloop

.Ldone:
    addq    $240, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   spark_rkupdate, .-spark_rkupdate
    .section .note.GNU-stack, "", @progbits
