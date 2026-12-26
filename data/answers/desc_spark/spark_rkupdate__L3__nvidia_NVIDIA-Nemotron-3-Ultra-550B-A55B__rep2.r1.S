.section .rodata
half:
    .quad 0x3fe0000000000000   # 0.5 in double precision

.section .text
.globl spark_rkupdate
.type spark_rkupdate, @function
spark_rkupdate:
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

    # Compute factor = c3 * dt / dx
    movapd  %xmm4, %xmm7        # c3
    mulsd   %xmm0, %xmm7        # c3 * dt
    divsd   %xmm1, %xmm7        # factor = c3 * dt / dx

    # Move constants to preserved registers
    movapd  %xmm2, %xmm8        # c1
    movapd  %xmm3, %xmm9        # c2
    movapd  %xmm7, %xmm10       # factor
    movapd  %xmm5, %xmm11       # smalldens
    movapd  %xmm6, %xmm12       # smalle

    # Check if n <= 0
    testq   %rdi, %rdi
    jle     .Lend

.Lloop:
    # Load s0 cell (6 doubles, but only need first 5)
    movsd   (%rsi), %xmm0           # density0
    movsd   8(%rsi), %xmm1          # vx0
    movsd   16(%rsi), %xmm2         # vy0
    movsd   24(%rsi), %xmm3         # vz0
    movsd   32(%rsi), %xmm4         # etot0

    # Load s cell (6 doubles, but only need first 5)
    movsd   (%rdx), %xmm5           # density
    movsd   8(%rdx), %xmm6          # vx
    movsd   16(%rdx), %xmm7         # vy
    movsd   24(%rdx), %xmm14        # vz
    movsd   32(%rdx), %xmm15        # etot

    # Compute conserved from s0
    mulsd   %xmm0, %xmm1            # momx0 = density0 * vx0
    mulsd   %xmm0, %xmm2            # momy0 = density0 * vy0
    mulsd   %xmm0, %xmm3            # momz0 = density0 * vz0
    mulsd   %xmm0, %xmm4            # energy0 = density0 * etot0
    # xmm0 = mass0 (density0)

    # Compute conserved from s
    mulsd   %xmm5, %xmm6            # momx = density * vx
    mulsd   %xmm5, %xmm7            # momy = density * vy
    mulsd   %xmm5, %xmm14           # momz = density * vz
    mulsd   %xmm5, %xmm15           # energy = density * etot
    # xmm5 = mass (density)

    # --- Mass ---
    movsd   40(%rcx), %xmm13        # flux_right mass
    subsd   (%rcx), %xmm13          # df_mass
    mulsd   %xmm8, %xmm0            # c1 * mass0
    mulsd   %xmm9, %xmm5            # c2 * mass
    mulsd   %xmm10, %xmm13          # factor * df_mass
    addsd   %xmm5, %xmm0
    subsd   %xmm13, %xmm0           # xmm0 = new_mass

    # --- x-momentum ---
    movsd   48(%rcx), %xmm13        # flux_right momx
    subsd   8(%rcx), %xmm13         # df_momx
    mulsd   %xmm8, %xmm1            # c1 * momx0
    mulsd   %xmm9, %xmm6            # c2 * momx
    mulsd   %xmm10, %xmm13          # factor * df_momx
    addsd   %xmm6, %xmm1
    subsd   %xmm13, %xmm1           # xmm1 = new_momx

    # --- y-momentum ---
    movsd   56(%rcx), %xmm13        # flux_right momy
    subsd   16(%rcx), %xmm13        # df_momy
    mulsd   %xmm8, %xmm2            # c1 * momy0
    mulsd   %xmm9, %xmm7            # c2 * momy
    mulsd   %xmm10, %xmm13          # factor * df_momy
    addsd   %xmm7, %xmm2
    subsd   %xmm13, %xmm2           # xmm2 = new_momy

    # --- z-momentum ---
    movsd   64(%rcx), %xmm13        # flux_right momz
    subsd   24(%rcx), %xmm13        # df_momz
    mulsd   %xmm8, %xmm3            # c1 * momz0
    mulsd   %xmm9, %xmm14           # c2 * momz
    mulsd   %xmm10, %xmm13          # factor * df_momz
    addsd   %xmm14, %xmm3
    subsd   %xmm13, %xmm3           # xmm3 = new_momz

    # --- Energy ---
    movsd   72(%rcx), %xmm13        # flux_right energy
    subsd   32(%rcx), %xmm13        # df_energy
    mulsd   %xmm8, %xmm4            # c1 * energy0
    mulsd   %xmm9, %xmm15           # c2 * energy
    mulsd   %xmm10, %xmm13          # factor * df_energy
    addsd   %xmm15, %xmm4
    subsd   %xmm13, %xmm4           # xmm4 = new_energy

    # New density = max(new_mass, smalldens)
    maxsd   %xmm11, %xmm0           # xmm0 = new_density

    # New velocities
    divsd   %xmm0, %xmm1            # new_vx
    divsd   %xmm0, %xmm2            # new_vy
    divsd   %xmm0, %xmm3            # new_vz

    # New total energy per mass
    divsd   %xmm0, %xmm4            # new_etot
    maxsd   %xmm12, %xmm4           # new_etot = max(new_etot, smalle)

    # Compute 0.5 * (vx^2 + vy^2 + vz^2)
    # Reload 0.5 constant (was overwritten by flux loads)
    movsd   half(%rip), %xmm13      # 0.5
    movapd  %xmm1, %xmm5
    mulsd   %xmm5, %xmm5            # vx^2
    movapd  %xmm2, %xmm6
    mulsd   %xmm6, %xmm6            # vy^2
    movapd  %xmm3, %xmm7
    mulsd   %xmm7, %xmm7            # vz^2
    addsd   %xmm6, %xmm5
    addsd   %xmm7, %xmm5            # xmm5 = v2
    mulsd   %xmm13, %xmm5           # xmm5 = 0.5 * v2

    # New internal energy per mass = new_etot - 0.5*v2, at least smalle
    movapd  %xmm4, %xmm6            # copy new_etot
    subsd   %xmm5, %xmm6            # new_eint
    maxsd   %xmm12, %xmm6           # new_eint = max(new_eint, smalle)

    # Store updated cell to s
    movsd   %xmm0, (%rdx)           # density
    movsd   %xmm1, 8(%rdx)          # vx
    movsd   %xmm2, 16(%rdx)         # vy
    movsd   %xmm3, 24(%rdx)         # vz
    movsd   %xmm4, 32(%rdx)         # etot
    movsd   %xmm6, 40(%rdx)         # eint

    # Advance pointers
    addq    $48, %rsi               # s0 += 6*8
    addq    $48, %rdx               # s  += 6*8
    addq    $40, %rcx               # flux += 5*8

    # Loop
    decq    %rdi
    jnz     .Lloop

.Lend:
    ret
.size spark_rkupdate, .-spark_rkupdate
