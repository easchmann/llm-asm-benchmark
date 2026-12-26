.section .rodata
.align 8
.Lhalf:
    .double 0.5

.section .text
.globl spark_rkupdate
.type spark_rkupdate, @function
spark_rkupdate:
    # Registers on entry (System V AMD64 ABI):
    # RDI = n (long)
    # RSI = s0 (const double*)
    # RDX = s (double*)
    # RCX = flux (const double*)
    # XMM0 = dt
    # XMM1 = dx
    # XMM2 = c1
    # XMM3 = c2
    # XMM4 = c3
    # XMM5 = smalldens
    # XMM6 = smalle

    # Compute factor = c3 * (dt / dx)
    vdivsd  %xmm0, %xmm1, %xmm7       # xmm7 = dt/dx
    vmulsd  %xmm4, %xmm7, %xmm7       # xmm7 = c3 * dt/dx (factor)
    # xmm4 (c3) is now free for temporary use

    # Main loop over cells
    .Lloop:
        # Load s0 cell (6 doubles)
        movsd   (%rsi), %xmm8          # dens0
        movsd   8(%rsi), %xmm9         # vx0
        movsd   16(%rsi), %xmm10       # vy0
        movsd   24(%rsi), %xmm11       # vz0
        movsd   32(%rsi), %xmm12       # etot0

        # Compute conserved variables from s0
        vmulsd  %xmm8, %xmm9, %xmm9    # momx0 = dens0 * vx0
        vmulsd  %xmm8, %xmm10, %xmm10  # momy0 = dens0 * vy0
        vmulsd  %xmm8, %xmm11, %xmm11  # momz0 = dens0 * vz0
        vmulsd  %xmm8, %xmm12, %xmm12  # energy0 = dens0 * etot0
        # xmm8 = mass0 (dens0)

        # Load s cell (6 doubles, internal energy not read)
        movsd   (%rdx), %xmm13         # dens1
        movsd   8(%rdx), %xmm14        # vx1
        movsd   16(%rdx), %xmm15       # vy1
        movsd   24(%rdx), %xmm0        # vz1
        movsd   32(%rdx), %xmm1        # etot1

        # Compute conserved variables from s
        vmulsd  %xmm13, %xmm14, %xmm14 # momx1 = dens1 * vx1
        vmulsd  %xmm13, %xmm15, %xmm15 # momy1 = dens1 * vy1
        vmulsd  %xmm13, %xmm0, %xmm0   # momz1 = dens1 * vz1
        vmulsd  %xmm13, %xmm1, %xmm1   # energy1 = dens1 * etot1
        # xmm13 = mass1 (dens1)

        # --- Update mass ---
        vmulsd  %xmm2, %xmm8, %xmm8    # c1 * mass0
        vmulsd  %xmm3, %xmm13, %xmm13  # c2 * mass1
        vaddsd  %xmm13, %xmm8, %xmm8   # c1*mass0 + c2*mass1
        movsd   (%rcx), %xmm4          # flux_l_mass
        movsd   40(%rcx), %xmm13       # flux_r_mass
        vsubsd  %xmm4, %xmm13, %xmm13  # dflux_mass
        vmulsd  %xmm7, %xmm13, %xmm13  # factor * dflux_mass
        vsubsd  %xmm13, %xmm8, %xmm8   # new_mass
        vmaxsd  %xmm5, %xmm8, %xmm8    # new_dens = max(new_mass, smalldens)

        # --- Update x-momentum ---
        vmulsd  %xmm2, %xmm9, %xmm9    # c1 * momx0
        vmulsd  %xmm3, %xmm14, %xmm14  # c2 * momx1
        vaddsd  %xmm14, %xmm9, %xmm9   # c1*momx0 + c2*momx1
        movsd   8(%rcx), %xmm4         # flux_l_momx
        movsd   48(%rcx), %xmm14       # flux_r_momx
        vsubsd  %xmm4, %xmm14, %xmm14  # dflux_momx
        vmulsd  %xmm7, %xmm14, %xmm14  # factor * dflux_momx
        vsubsd  %xmm14, %xmm9, %xmm9   # new_momx

        # --- Update y-momentum ---
        vmulsd  %xmm2, %xmm10, %xmm10  # c1 * momy0
        vmulsd  %xmm3, %xmm15, %xmm15  # c2 * momy1
        vaddsd  %xmm15, %xmm10, %xmm10 # c1*momy0 + c2*momy1
        movsd   16(%rcx), %xmm4        # flux_l_momy
        movsd   56(%rcx), %xmm15       # flux_r_momy
        vsubsd  %xmm4, %xmm15, %xmm15  # dflux_momy
        vmulsd  %xmm7, %xmm15, %xmm15  # factor * dflux_momy
        vsubsd  %xmm15, %xmm10, %xmm10 # new_momy

        # --- Update z-momentum ---
        vmulsd  %xmm2, %xmm11, %xmm11  # c1 * momz0
        vmulsd  %xmm3, %xmm0, %xmm0    # c2 * momz1
        vaddsd  %xmm0, %xmm11, %xmm11  # c1*momz0 + c2*momz1
        movsd   24(%rcx), %xmm4        # flux_l_momz
        movsd   64(%rcx), %xmm0        # flux_r_momz
        vsubsd  %xmm4, %xmm0, %xmm0    # dflux_momz
        vmulsd  %xmm7, %xmm0, %xmm0    # factor * dflux_momz
        vsubsd  %xmm0, %xmm11, %xmm11  # new_momz

        # --- Update energy ---
        vmulsd  %xmm2, %xmm12, %xmm12  # c1 * energy0
        vmulsd  %xmm3, %xmm1, %xmm1    # c2 * energy1
        vaddsd  %xmm1, %xmm12, %xmm12  # c1*energy0 + c2*energy1
        movsd   32(%rcx), %xmm4        # flux_l_energy
        movsd   72(%rcx), %xmm1        # flux_r_energy
        vsubsd  %xmm4, %xmm1, %xmm1    # dflux_energy
        vmulsd  %xmm7, %xmm1, %xmm1    # factor * dflux_energy
        vsubsd  %xmm1, %xmm12, %xmm12  # new_energy

        # Now we have in registers:
        # xmm8 = new_dens
        # xmm9 = new_momx
        # xmm10 = new_momy
        # xmm11 = new_momz
        # xmm12 = new_energy

        # Compute velocities
        vdivsd  %xmm8, %xmm9, %xmm9    # vx = new_momx / new_dens
        vdivsd  %xmm8, %xmm10, %xmm10  # vy = new_momy / new_dens
        vdivsd  %xmm8, %xmm11, %xmm11  # vz = new_momz / new_dens
        vdivsd  %xmm8, %xmm12, %xmm12  # etot = new_energy / new_dens
        vmaxsd  %xmm6, %xmm12, %xmm12  # etot = max(etot, smalle)

        # Compute internal energy
        vmovsd  %xmm12, %xmm13         # save etot
        vmulsd  %xmm9, %xmm9, %xmm9    # vx^2
        vmulsd  %xmm10, %xmm10, %xmm10 # vy^2
        vmulsd  %xmm11, %xmm11, %xmm11 # vz^2
        vaddsd  %xmm10, %xmm9, %xmm9   # vx^2 + vy^2
        vaddsd  %xmm11, %xmm9, %xmm9   # vel_sq = vx^2+vy^2+vz^2
        vmulsd  .Lhalf(%rip), %xmm9, %xmm9 # 0.5 * vel_sq
        vsubsd  %xmm9, %xmm13, %xmm12  # eint = etot - 0.5*vel_sq
        vmaxsd  %xmm6, %xmm12, %xmm12  # eint = max(eint, smalle)

        # Store updated cell (6 doubles)
        movsd   %xmm8, (%rdx)          # density
        movsd   %xmm9, 8(%rdx)         # vx
        movsd   %xmm10, 16(%rdx)       # vy
        movsd   %xmm11, 24(%rdx)       # vz
        movsd   %xmm13, 32(%rdx)       # total energy per mass
        movsd   %xmm12, 40(%rdx)       # internal energy per mass

        # Advance pointers
        addq    $48, %rsi              # s0 += 6*8
        addq    $48, %rdx              # s  += 6*8
        addq    $40, %rcx              # flux += 5*8 (next left face)
        decq    %rdi                   # n--
        jne     .Lloop

    ret
.size spark_rkupdate, .-spark_rkupdate
