    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

spark_rkupdate:
    # long n              -> %rdi
    # const double *s0    -> %rsi
    # double *s           -> %rdx
    # const double *flux  -> %rcx
    # double dt           -> %xmm0
    # double dx           -> %xmm1
    # double c1           -> %xmm2
    # double c2           -> %xmm3
    # double c3           -> %xmm4
    # double smalldens    -> %xmm5
    # double smalle       -> %xmm6

    testq   %rdi, %rdi
    jle     .Ldone

    # fac = -c3 * dt / dx   (so flux term is + fac*(fR - fL))
    vdivsd  %xmm1, %xmm0, %xmm7         # dt/dx
    vmulsd  %xmm4, %xmm7, %xmm7         # c3*dt/dx
    vxorpd  %xmm8, %xmm8, %xmm8
    vsubsd  %xmm7, %xmm8, %xmm7         # fac = -(c3*dt/dx)
    vbroadcastsd %xmm7, %ymm7           # ymm7 = fac (4 lanes)

    vbroadcastsd %xmm2, %ymm2           # c1
    vbroadcastsd %xmm3, %ymm3           # c2

    # constant 0.5 in xmm15
    movq    $0x3FE0000000000000, %rax
    vmovq   %rax, %xmm15

    xorq    %r8, %r8                    # i = 0

.Lloop:
    # byte offsets
    leaq    (%r8,%r8,2), %r9            # 3*i
    shlq    $4, %r9                     # 48*i  -> offset into s0 / s
    leaq    (%r8,%r8,4), %r10           # 5*i
    shlq    $3, %r10                    # 40*i  -> offset into flux (left face)

    # ---- load old states ----
    # cell layout: [dens, vx, vy, vz, etot, eint]
    vmovupd (%rsi,%r9), %ymm0           # s0: dens, vx, vy, vz
    vmovsd  32(%rsi,%r9), %xmm1         # s0: etot
    vmovupd (%rdx,%r9), %ymm8           # s : dens, vx, vy, vz
    vmovsd  32(%rdx,%r9), %xmm9         # s : etot

    # ---- conserved values ----
    # u0 = [d0, d0*vx0, d0*vy0, d0*vz0], e0c = d0*etot0
    vbroadcastsd (%rsi,%r9), %ymm10     # d0 in all lanes
    vmulsd  %xmm10, %xmm1, %xmm1        # d0*etot0
    vmulpd  %ymm10, %ymm0, %ymm0        # d0*[d0,vx0,vy0,vz0] (lane0 = d0*d0)
    vblendpd $1, %ymm10, %ymm0, %ymm0   # lane0 <- d0

    vbroadcastsd (%rdx,%r9), %ymm11     # d in all lanes
    vmulsd  %xmm11, %xmm9, %xmm9        # d*etot
    vmulpd  %ymm11, %ymm8, %ymm8
    vblendpd $1, %ymm11, %ymm8, %ymm8   # lane0 <- d

    # combo = c1*u0 + c2*u
    vmulpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm8, %ymm8
    vaddpd  %ymm8, %ymm0, %ymm0         # ymm0 = [mass, mx, my, mz]
    vmulsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm3, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm1, %xmm1         # xmm1 = energy conserved

    # ---- flux differences ----
    vmovupd (%rcx,%r10), %ymm12         # fL: mass, mx, my, mz
    vmovsd  32(%rcx,%r10), %xmm13       # fL: energy
    vmovupd 40(%rcx,%r10), %ymm14       # fR: mass, mx, my, mz
    vmovsd  72(%rcx,%r10), %xmm9        # fR: energy

    vsubpd  %ymm12, %ymm14, %ymm14      # fR - fL (4 comps)
    vsubsd  %xmm13, %xmm9, %xmm9        # fR - fL (energy)

    vmulpd  %ymm7, %ymm14, %ymm14
    vaddpd  %ymm14, %ymm0, %ymm0        # final [mass, mx, my, mz]
    vmulsd  %xmm7, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm1, %xmm1         # final energy

    # ---- new density ----
    vmaxsd  %xmm5, %xmm0, %xmm10        # dnew = max(mass, smalldens)
    vbroadcastsd %xmm10, %ymm11         # dnew in all lanes

    # ---- new velocities: mom / dnew ----
    vdivpd  %ymm11, %ymm0, %ymm0        # [mass/d, vx, vy, vz]

    # ---- new total energy ----
    vdivsd  %xmm10, %xmm1, %xmm1        # etot = E/dnew
    vmaxsd  %xmm6, %xmm1, %xmm1         # max(etot, smalle)

    # ---- kinetic energy: 0.5*(vx^2+vy^2+vz^2) ----
    vmulpd  %ymm0, %ymm0, %ymm8         # [.., vx^2, vy^2, vz^2]
    vextractf128 $1, %ymm8, %xmm9       # [vy^2, vz^2]
    vunpckhpd %xmm8, %xmm8, %xmm12      # [vx^2, vx^2]
    vaddsd  %xmm12, %xmm9, %xmm12       # vy^2 + vx^2
    vunpckhpd %xmm9, %xmm9, %xmm9       # vz^2
    vaddsd  %xmm9, %xmm12, %xmm12       # vx^2+vy^2+vz^2
    vmulsd  %xmm15, %xmm12, %xmm12      # 0.5*v^2

    vsubsd  %xmm12, %xmm1, %xmm13       # eint = etot - ke
    vmaxsd  %xmm6, %xmm13, %xmm13       # max(eint, smalle)

    # ---- store ----
    vblendpd $1, %ymm11, %ymm0, %ymm0   # lane0 <- dnew
    vmovupd %ymm0, (%rdx,%r9)
    vmovsd  %xmm1, 32(%rdx,%r9)
    vmovsd  %xmm13, 40(%rdx,%r9)

    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lloop

.Ldone:
    vzeroupper
    ret

    .size spark_rkupdate, .-spark_rkupdate
    .section .note.GNU-stack,"",@progbits
