.text
.globl spark_rkupdate
.type spark_rkupdate, @function

spark_rkupdate:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $352, %rsp

    movq    %rdi, %rbx      # n
    movq    %rsi, %r12      # s0
    movq    %rdx, %r13      # s
    movq    %rcx, %r14      # flux

    # Save scalar arguments to stack (offsets from rbp, after push of r15 etc.)
    # Arguments: dt, dx, c1, c2, c3, smalldens, smalle
    movsd   %xmm0, -8(%rbp)     # dt
    movsd   %xmm1, -16(%rbp)    # dx
    movsd   %xmm2, -24(%rbp)    # c1
    movsd   %xmm3, -32(%rbp)    # c2
    movsd   %xmm4, -40(%rbp)    # c3
    movsd   %xmm5, -48(%rbp)    # smalldens
    movsd   %xmm6, -56(%rbp)    # smalle

    # Constant 0.5
    movl    $0x3FE00000, %eax
    shlq    $32, %rax
    movq    %rax, -64(%rbp)

    # factor = c3 * dt / dx
    movsd   -40(%rbp), %xmm0    # c3
    mulsd   -8(%rbp), %xmm0     # * dt
    divsd   -16(%rbp), %xmm0    # / dx
    movsd   %xmm0, -72(%rbp)    # store factor

    testq   %rbx, %rbx
    je      .Ldone

    xorq    %r15, %r15          # loop counter i = 0

.Lloop:
    # Compute base pointers
    movq    %r15, %rax
    imulq   $48, %rax           # i * 48 (bytes for 6 doubles)
    movq    %r15, %rcx
    imulq   $40, %rcx           # i * 40 (bytes for 5 flux components)

    leaq    (%r12, %rax), %r8   # &s0[6*i]
    leaq    (%r13, %rax), %r9   # &s[6*i]
    leaq    (%r14, %rcx), %rdx  # &flux[5*i]
    leaq    40(%rdx), %rsi      # &flux[5*(i+1)]

    # Load s0 values: density at 0, vx at 8, vy at 16, vz at 24, e at 32
    # Compute conserved values for s0:
    # rho, rho*vx, rho*vy, rho*vz, rho*e
    movsd   0(%r8), %xmm0       # rho
    mulsd   8(%r8), %xmm0       # rho*vx
    movsd   %xmm0, -80(%rbp)
    movsd   0(%r8), %xmm0       # rho
    mulsd   16(%r8), %xmm0      # rho*vy
    movsd   %xmm0, -88(%rbp)
    movsd   0(%r8), %xmm0       # rho
    mulsd   24(%r8), %xmm0      # rho*vz
    movsd   %xmm0, -96(%rbp)
    movsd   0(%r8), %xmm0       # rho
    mulsd   32(%r8), %xmm0      # rho*e
    movsd   %xmm0, -104(%rbp)
    movsd   0(%r8), %xmm0       # rho
    movsd   %xmm0, -112(%rbp)

    # Load s values (only need rho, rho*vx, rho*vy, rho*vz, rho*e; not ie)
    # s holds: density, vx, vy, vz, e, ie
    movsd   0(%r9), %xmm0       # rho
    mulsd   8(%r9), %xmm0       # rho*vx
    movsd   %xmm0, -120(%rbp)
    movsd   0(%r9), %xmm0       # rho
    mulsd   16(%r9), %xmm0      # rho*vy
    movsd   %xmm0, -128(%rbp)
    movsd   0(%r9), %xmm0       # rho
    mulsd   24(%r9), %xmm0      # rho*vz
    movsd   %xmm0, -136(%rbp)
    movsd   0(%r9), %xmm0       # rho
    mulsd   32(%r9), %xmm0      # rho*e
    movsd   %xmm0, -144(%rbp)
    movsd   0(%r9), %xmm0       # rho
    movsd   %xmm0, -152(%rbp)

    # factor = c3*dt/dx
    movsd   -72(%rbp), %xmm0

    # Flux differences: right face (i+1) minus left face (i)
    # mass
    movsd   0(%rsi), %xmm1      # flux[5*(i+1)+0]
    movsd   0(%rdx), %xmm2      # flux[5*i+0]
    subsd   %xmm2, %xmm1        # diff
    mulsd   %xmm0, %xmm1        # * factor
    movsd   %xmm1, -160(%rbp)
    # x-momentum
    movsd   8(%rsi), %xmm1
    movsd   8(%rdx), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -168(%rbp)
    # y-momentum
    movsd   16(%rsi), %xmm1
    movsd   16(%rdx), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -176(%rbp)
    # z-momentum
    movsd   24(%rsi), %xmm1
    movsd   24(%rdx), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -184(%rbp)
    # energy
    movsd   32(%rsi), %xmm1
    movsd   32(%rdx), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -192(%rbp)

    # Compute new_mass = c1*rho_s0 + c2*rho_s - factor*(flux_diff)
    movsd   -24(%rbp), %xmm0    # c1
    movsd   -112(%rbp), %xmm1   # rho_s0
    mulsd   %xmm1, %xmm0
    movsd   -32(%rbp), %xmm2    # c2
    movsd   -152(%rbp), %xmm3   # rho_s
    mulsd   %xmm3, %xmm2
    addsd   %xmm0, %xmm2
    movsd   -160(%rbp), %xmm4   # flux_diff_mass
    subsd   %xmm4, %xmm2
    movsd   -48(%rbp), %xmm5    # smalldens
    ucomisd %xmm5, %xmm2
    jb      .Lmass_small
    jmp     .Lmass_ok
.Lmass_small:
    movsd   %xmm5, %xmm2
.Lmass_ok:
    movsd   %xmm2, -200(%rbp)   # new_mass
    movsd   %xmm2, 0(%r9)

    # new_vx = (c1*rho_s0*vx_s0 + c2*rho_s*vx_s - factor*flux_diff_vx) / new_mass
    movsd   -24(%rbp), %xmm0    # c1
    movsd   -80(%rbp), %xmm1    # rho_s0*vx_s0
    mulsd   %xmm1, %xmm0
    movsd   -32(%rbp), %xmm2    # c2
    movsd   -120(%rbp), %xmm3   # rho_s*vx_s
    mulsd   %xmm3, %xmm2
    addsd   %xmm0, %xmm2
    movsd   -168(%rbp), %xmm4   # flux_diff_vx
    subsd   %xmm4, %xmm2
    movsd   -200(%rbp), %xmm0   # new_mass
    divsd   %xmm0, %xmm2
    movsd   %xmm2, 8(%r9)

    # new_vy
    movsd   -24(%rbp), %xmm0
    movsd   -88(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -32(%rbp), %xmm2
    movsd   -128(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm0, %xmm2
    movsd   -176(%rbp), %xmm4
    subsd   %xmm4, %xmm2
    movsd   -200(%rbp), %xmm0
    divsd   %xmm0, %xmm2
    movsd   %xmm2, 16(%r9)

    # new_vz
    movsd   -24(%rbp), %xmm0
    movsd   -96(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -32(%rbp), %xmm2
    movsd   -136(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm0, %xmm2
    movsd   -184(%rbp), %xmm4
    subsd   %xmm4, %xmm2
    movsd   -200(%rbp), %xmm0
    divsd   %xmm0, %xmm2
    movsd   %xmm2, 24(%r9)

    # new_e_per_mass = (c1*rho_s0*e_s0 + c2*rho_s*e_s - factor*flux_diff_e) / new_mass
    movsd   -24(%rbp), %xmm0
    movsd   -104(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -32(%rbp), %xmm2
    movsd   -144(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm0, %xmm2
    movsd   -192(%rbp), %xmm4
    subsd   %xmm4, %xmm2
    movsd   -200(%rbp), %xmm0
    divsd   %xmm0, %xmm2
    movsd   -56(%rbp), %xmm3    # smalle
    ucomisd %xmm3, %xmm2
    jb      .Le_small
    jmp     .Le_ok
.Le_small:
    movsd   %xmm3, %xmm2
.Le_ok:
    movsd   %xmm2, -208(%rbp)   # new_e_per_mass
    movsd   %xmm2, 32(%r9)

    # Compute internal energy: ie = e_per_mass - 0.5*(vx^2+vy^2+vz^2)
    # Load the newly computed velocities from memory
    movsd   8(%r9), %xmm0       # vx
    mulsd   %xmm0, %xmm0        # vx^2
    movsd   16(%r9), %xmm1      # vy
    mulsd   %xmm1, %xmm1        # vy^2
    addsd   %xmm0, %xmm1
    movsd   24(%r9), %xmm2      # vz
    mulsd   %xmm2, %xmm2        # vz^2
    addsd   %xmm1, %xmm2        # vx^2+vy^2+vz^2
    movsd   -64(%rbp), %xmm3    # 0.5
    mulsd   %xmm3, %xmm2        # 0.5*(v^2)
    movsd   -208(%rbp), %xmm0   # e_per_mass
    subsd   %xmm2, %xmm0        # ie
    movsd   -56(%rbp), %xmm1    # smalle
    ucomisd %xmm1, %xmm0
    jb      .Lie_small
    jmp     .Lie_ok
.Lie_small:
    movsd   %xmm1, %xmm0
.Lie_ok:
    movsd   %xmm0, 40(%r9)

    # Increment loop counter
    addq    $1, %r15
    cmpq    %rbx, %r15
    jne     .Lloop

.Ldone:
    add     $352, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size spark_rkupdate, .-spark_rkupdate
