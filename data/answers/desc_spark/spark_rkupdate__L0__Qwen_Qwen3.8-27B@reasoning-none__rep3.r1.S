    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

# ABI: rdi=n, rsi=s0, rdx=s, rcx=flux
#      xmm0=dt, xmm1=dx, xmm2=c1, xmm3=c2, xmm4=c3, xmm5=smalldens, xmm6=smalle

spark_rkupdate:
    push    %rbp
    push    %r15
    push    %r14
    push    %r13
    push    %r12
    push    %rbx
    push    %r10
    push    %r11

    divsd   %xmm1, %xmm0            # xmm0 = r = dt/dx
    movapd  %xmm0, %xmm8            # xmm8 = r
    movapd  %xmm2, %xmm9            # xmm9 = c1
    movapd  %xmm3, %xmm10           # xmm10 = c2
    movapd  %xmm4, %xmm11           # xmm11 = c3
    movapd  %xmm5, %xmm12           # xmm12 = smalldens
    movapd  %xmm6, %xmm13           # xmm13 = smalle

    movq    %rdi, %r15
    xorl    %r12d, %r12d
    cmpq    %r15, %r12
    je      .Lend

.Lloop:
    # rbx = s0 + 6*i
    leaq    (%rsi,%r12,8), %rbx
    leaq    32(%rsi,%r12,8), %rbx

    # r10 = s + 6*i
    leaq    (%rdx,%r12,8), %r10
    leaq    32(%rdx,%r12,8), %r10

    # r11 = flux + 5*i
    leaq    (%rcx,%r12,8), %r11
    leaq    32(%rcx,%r12,8), %r11

    # r14 = flux + 5*(i+1)
    leaq    8(%rcx,%r12,8), %r14
    leaq    40(%rcx,%r12,8), %r14

    # u0: load from s0 cell
    movsd   0(%rbx),  %xmm16
    movsd   8(%rbx),  %xmm17
    movsd   16(%rbx), %xmm15
    movsd   24(%rbx), %xmm14
    movsd   32(%rbx), %xmm7

    # u0[1] = rho0 * vx0
    mulsd   %xmm16, %xmm17
    # u0[2] = rho0 * vy0
    mulsd   %xmm16, %xmm15
    # u0[3] = rho0 * vz0
    mulsd   %xmm16, %xmm14
    # u0[4] = rho0 * e0
    mulsd   %xmm16, %xmm7

    # us: load from s cell (density and total energy only, but we need all for us array)
    # Actually us[v] = s[6*i+v] * s[6*i+0] for v=0..4
    # us[0] = s[dens]
    # us[1] = s[dens]*s[velx]
    # etc.
    movsd   0(%r10),  %xmm1
    movsd   8(%r10),  %xmm0
    movsd   16(%r10), %xmm2
    movsd   24(%r10), %xmm3
    movsd   32(%r10), %xmm4

    # us[1] = s[dens] * s[velx]
    mulsd   %xmm1, %xmm0
    # us[2] = s[dens] * s[vely]
    mulsd   %xmm1, %xmm2
    # us[3] = s[dens] * s[velz]
    mulsd   %xmm1, %xmm3
    # us[4] = s[dens] * s[ener]
    mulsd   %xmm1, %xmm4

    # u[0] = c1*u0[0] + c2*us[0] + c3*(-r*(fr[0]-fl[0]))
    # c1*u0[0]
    mulsd   %xmm9, %xmm16
    # c2*us[0]
    mulsd   %xmm10, %xmm1
    addsd   %xmm1, %xmm16
    # flux term: -(r*(fr[0]-fl[0]))*c3
    movsd   0(%r11), %xmm5     # fl[0]
    movsd   0(%r14), %xmm6     # fr[0]
    subsd   %xmm5, %xmm6       # fr-fl
    mulsd   %xmm8, %xmm6       # r*(fr-fl)
    mulsd   %xmm11, %xmm6      # c3*r*(fr-fl)
    # negate: use xorpd with -0.0
    orpd    .Lmask(%rip), %xmm6
    addsd   %xmm6, %xmm16      # u[0]

    # u[1] = c1*u0[1] + c2*us[1] + c3*(-r*(fr[1]-fl[1]))
    mulsd   %xmm9, %xmm17      # c1*u0[1]
    mulsd   %xmm10, %xmm0      # c2*us[1]
    addsd   %xmm0, %xmm17
    movsd   8(%r11), %xmm5
    movsd   8(%r14), %xmm6
    subsd   %xmm5, %xmm6
    mulsd   %xmm8, %xmm6
    mulsd   %xmm11, %xmm6
    orpd    .Lmask(%rip), %xmm6
    addsd   %xmm6, %xmm17      # u[1]

    # u[2] = c1*u0[2] + c2*us[2] + c3*(-r*(fr[2]-fl[2]))
    mulsd   %xmm9, %xmm15      # c1*u0[2]
    mulsd   %xmm10, %xmm2      # c2*us[2]
    addsd   %xmm2, %xmm15
    movsd   16(%r11), %xmm5
    movsd   16(%r14), %xmm6
    subsd   %xmm5, %xmm6
    mulsd   %xmm8, %xmm6
    mulsd   %xmm11, %xmm6
    orpd    .Lmask(%rip), %xmm6
    addsd   %xmm6, %xmm15      # u[2]

    # u[3] = c1*u0[3] + c2*us[3] + c3*(-r*(fr[3]-fl[3]))
    mulsd   %xmm9, %xmm14      # c1*u0[3]
    mulsd   %xmm10, %xmm3      # c2*us[3]
    addsd   %xmm3, %xmm14
    movsd   24(%r11), %xmm5
    movsd   24(%r14), %xmm6
    subsd   %xmm5, %xmm6
    mulsd   %xmm8, %xmm6
    mulsd   %xmm11, %xmm6
    orpd    .Lmask(%rip), %xmm6
    addsd   %xmm6, %xmm14      # u[3]

    # u[4] = c1*u0[4] + c2*us[4] + c3*(-r*(fr[4]-fl[4]))
    mulsd   %xmm9, %xmm7       # c1*u0[4]
    mulsd   %xmm10, %xmm4      # c2*us[4]
    addsd   %xmm4, %xmm7
    movsd   32(%r11), %xmm5
    movsd   32(%r14), %xmm6
    subsd   %xmm5, %xmm6
    mulsd   %xmm8, %xmm6
    mulsd   %xmm11, %xmm6
    orpd    .Lmask(%rip), %xmm6
    addsd   %xmm6, %xmm7       # u[4]

    # rho = u[0] > smalldens ? u[0] : smalldens
    maxsd   %xmm12, %xmm16     # xmm16 = rho

    # Save u[1],u[2],u[3] for velocity computation
    movapd  %xmm17, %xmm5     # vx numerator
    movapd  %xmm15, %xmm6     # vy numerator
    movapd  %xmm14, %xmm3     # vz numerator

    divsd   %xmm16, %xmm5     # vx = u[1]/rho
    divsd   %xmm16, %xmm6     # vy = u[2]/rho
    divsd   %xmm16, %xmm3     # vz = u[3]/rho

    divsd   %xmm16, %xmm7     # e = u[4]/rho
    maxsd   %xmm13, %xmm7     # e = max(smalle, e)

    # kinetic energy = 0.5*(vx^2 + vy^2 + vz^2)
    mulsd   %xmm5, %xmm0      # vx^2
    mulsd   %xmm6, %xmm2      # vy^2
    mulsd   %xmm3, %xmm1      # vz^2
    addsd   %xmm2, %xmm0      # vx^2 + vy^2
    addsd   %xmm1, %xmm0      # + vz^2
    mulsd   .Lhalf(%rip), %xmm0  # * 0.5

    subsd   %xmm0, %xmm7      # ei = e - ke
    maxsd   %xmm13, %xmm7     # eint = max(smalle, ei)

    # Store results to s[6*i+...]
    movsd   %xmm16, 0(%r10)   # DENS
    movsd   %xmm5,  8(%r10)   # VELX
    movsd   %xmm6,  16(%r10)  # VELY
    movsd   %xmm3,  24(%r10)  # VELZ
    movsd   %xmm7,  32(%r10)  # ENER (total energy per unit mass = e)
    movsd   %xmm7,  40(%r10)  # EINT

    incq    %r12
    cmpq    %r15, %r12
    jl      .Lloop

.Lend:
    popq    %r11
    popq    %r10
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

.Lhalf:
    .quad   0x3FE0000000000000    # 0.5
.Lmask:
    .quad   0x8000000000000000    # -0.0 (sign flip mask for doubles)
    .quad   0x8000000000000000
    .size spark_rkupdate, .-spark_rkupdate
