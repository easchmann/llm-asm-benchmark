.globl spark_rkupdate

.text
spark_rkupdate:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $16, %rsp           # allocate space for factor
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15          # n
    movq    %rsi, %rbx          # s0
    movq    %rdx, %r12          # s
    movq    %rcx, %r13          # flux

    # Compute factor = c3*dt/dx and store on stack at -8(%rbp)
    vdivsd  %xmm1, %xmm0, %xmm7
    vmulsd  %xmm4, %xmm7, %xmm7
    movsd   %xmm7, -8(%rbp)

    # Keep constants in xmm registers for scalar loop
    # We'll use xmm14 = c1, xmm15 = c2, and stack for smalldens, smalle.
    movsd   %xmm2, %xmm14       # c1
    movsd   %xmm3, %xmm15       # c2
    movsd   %xmm5, -16(%rbp)    # smalldens
    movsd   %xmm6, -24(%rbp)    # smalle

    xorl    %eax, %eax          # i = 0

.Lloop:
    testq   %r15, %r15
    jle     .Ldone

    leaq    (%rbx,%rax,8), %rsi   # s0 + 6*i*8
    leaq    (%r12,%rax,8), %rdi   # s   + 6*i*8
    leaq    (%r13,%rax,8), %rcx   # flux + 5*i*8
    leaq    40(%rcx), %rdx        # flux + 5*(i+1)*8

    # Load s0
    movsd   0(%rsi), %xmm0   # rho0
    movsd   8(%rsi), %xmm1   # vx0
    movsd   16(%rsi), %xmm2  # vy0
    movsd   24(%rsi), %xmm3  # vz0
    movsd   32(%rsi), %xmm4  # e_total0

    # Load s
    movsd   0(%rdi), %xmm5   # rho
    movsd   8(%rdi), %xmm6   # vx
    movsd   16(%rdi), %xmm7  # vy
    movsd   24(%rdi), %xmm8  # vz
    movsd   32(%rdi), %xmm9  # e_total

    # mass = c1*rho0 + c2*rho
    movsd   %xmm14, %xmm10
    mulsd   %xmm0, %xmm10    # c1*rho0
    movsd   %xmm15, %xmm11
    mulsd   %xmm5, %xmm11    # c2*rho
    addsd   %xmm11, %xmm10   # mass -> xmm10

    # mx = c1*rho0*vx0 + c2*rho*vx
    movsd   (%rsi), %xmm11
    mulsd   8(%rsi), %xmm11
    mulsd   %xmm14, %xmm11
    movsd   (%rdi), %xmm12
    mulsd   8(%rdi), %xmm12
    mulsd   %xmm15, %xmm12
    addsd   %xmm12, %xmm11   # mx -> xmm11

    # my = c1*rho0*vy0 + c2*rho*vy
    movsd   (%rsi), %xmm12
    mulsd   16(%rsi), %xmm12
    mulsd   %xmm14, %xmm12
    movsd   (%rdi), %xmm13
    mulsd   16(%rdi), %xmm13
    mulsd   %xmm15, %xmm13
    addsd   %xmm13, %xmm12   # my -> xmm12

    # mz = c1*rho0*vz0 + c2*rho*vz
    movsd   (%rsi), %xmm13
    mulsd   24(%rsi), %xmm13
    mulsd   %xmm14, %xmm13
    movsd   (%rdi), %xmm0
    mulsd   24(%rdi), %xmm0
    mulsd   %xmm15, %xmm0
    addsd   %xmm0, %xmm13    # mz -> xmm13

    # energy = c1*rho0*e0 + c2*rho*e
    movsd   (%rsi), %xmm0
    mulsd   32(%rsi), %xmm0
    mulsd   %xmm14, %xmm0
    movsd   (%rdi), %xmm1
    mulsd   32(%rdi), %xmm1
    mulsd   %xmm15, %xmm1
    addsd   %xmm1, %xmm0     # energy -> xmm0

    # Load flux left
    movsd   0(%rcx), %xmm1   # left_mass
    movsd   8(%rcx), %xmm2   # left_mx
    movsd   16(%rcx), %xmm3  # left_my
    movsd   24(%rcx), %xmm4  # left_mz
    movsd   32(%rcx), %xmm5  # left_energy

    # Load flux right
    movsd   0(%rdx), %xmm6   # right_mass
    movsd   8(%rdx), %xmm7   # right_mx
    movsd   16(%rdx), %xmm8  # right_my
    movsd   24(%rdx), %xmm9  # right_mz
    movsd   32(%rdx), %xmm15 # right_energy

    # right - left
    subsd   %xmm1, %xmm6
    subsd   %xmm2, %xmm7
    subsd   %xmm3, %xmm8
    subsd   %xmm4, %xmm9
    subsd   %xmm5, %xmm15

    # Multiply by factor
    movsd   -8(%rbp), %xmm14
    mulsd   %xmm14, %xmm6
    mulsd   %xmm14, %xmm7
    mulsd   %xmm14, %xmm8
    mulsd   %xmm14, %xmm9
    mulsd   %xmm14, %xmm15

    # Subtract flux term from conserved values
    subsd   %xmm6,  %xmm10   # mass
    subsd   %xmm7,  %xmm11   # mx
    subsd   %xmm8,  %xmm12   # my
    subsd   %xmm9,  %xmm13   # mz
    subsd   %xmm15, %xmm0    # energy

    # Apply smalldens to mass
    movsd   -16(%rbp), %xmm1
    maxsd   %xmm1, %xmm10    # rho = max(mass, smalldens)

    # Compute velocities = momentum / rho
    divsd   %xmm10, %xmm11   # vx
    divsd   %xmm10, %xmm12   # vy
    divsd   %xmm10, %xmm13   # vz

    # total energy per mass = energy / rho
    divsd   %xmm10, %xmm0    # e_total

    # Apply smalle to e_total
    movsd   -24(%rbp), %xmm1
    maxsd   %xmm1, %xmm0     # e_total = max(e_total, smalle)

    # internal energy = e_total - 0.5*(vx^2+vy^2+vz^2)
    movsd   .Lhalf(%rip), %xmm2
    movsd   %xmm11, %xmm3
    mulsd   %xmm11, %xmm3    # vx^2
    movsd   %xmm12, %xmm4
    mulsd   %xmm12, %xmm4    # vy^2
    addsd   %xmm4, %xmm3
    movsd   %xmm13, %xmm4
    mulsd   %xmm13, %xmm4    # vz^2
    addsd   %xmm4, %xmm3
    mulsd   %xmm2, %xmm3     # 0.5*(v^2)
    movsd   %xmm0, %xmm5
    subsd   %xmm3, %xmm5     # e_internal = e_total - 0.5*v^2
    maxsd   %xmm1, %xmm5     # apply smalle

    # Store results
    movsd   %xmm10, 0(%rdi)   # rho
    movsd   %xmm11, 8(%rdi)   # vx
    movsd   %xmm12, 16(%rdi)  # vy
    movsd   %xmm13, 24(%rdi)  # vz
    movsd   %xmm0,  32(%rdi)  # e_total
    movsd   %xmm5,  40(%rdi)  # e_internal

    decq    %r15
    incq    %rax
    jmp     .Lloop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    movq    %rbp, %rsp
    popq    %rbp
    ret

.section .rodata
.align 8
.Lhalf: .double 0.5

