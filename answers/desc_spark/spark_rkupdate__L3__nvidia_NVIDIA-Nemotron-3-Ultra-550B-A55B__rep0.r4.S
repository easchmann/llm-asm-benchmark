.section .rodata
.align 8
.LC_half:
    .double 0.5

.section .text
.globl spark_rkupdate
.type spark_rkupdate, @function
spark_rkupdate:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13

    # Arguments:
    # RDI = n, RSI = s0, RDX = s, RCX = flux
    # XMM0 = dt, XMM1 = dx, XMM2 = c1, XMM3 = c2, XMM4 = c3, XMM5 = smalldens, XMM6 = smalle

    # Copy pointers to caller-saved registers for incrementing
    movq    %rsi, %r9        # r9 = s0 pointer
    movq    %rdx, %r10       # r10 = s pointer
    movq    %rcx, %r11       # r11 = flux_left pointer
    movq    %rdi, %r8        # r8 = loop counter n

    # Precompute constants
    vdivsd  %xmm1, %xmm0, %xmm7        # xmm7 = dt/dx
    vmulsd  %xmm4, %xmm7, %xmm8        # xmm8 = c3 * dt/dx

    # Keep scalar constants in XMM registers
    vmovapd %xmm2, %xmm9               # xmm9 = c1
    vmovapd %xmm3, %xmm10              # xmm10 = c2
    vmovapd %xmm8, %xmm11              # xmm11 = c3*dt/dx
    vmovapd %xmm5, %xmm12              # xmm12 = smalldens
    vmovapd %xmm6, %xmm13              # xmm13 = smalle

    # Broadcast constants to YMM for vector operations (4 doubles)
    vbroadcastsd %xmm9, %ymm9          # ymm9 = c1
    vbroadcastsd %xmm10, %ymm10        # ymm10 = c2
    vbroadcastsd %xmm11, %ymm11        # ymm11 = c3*dt/dx

.Lloop:
    testq   %r8, %r8
    jz      .Lend

    # Load s0 cell: density, vx, vy, vz, total_energy
    vmovsd  (%r9), %xmm14              # xmm14 = s0_density
    vmovsd  8(%r9), %xmm0              # xmm0 = s0_vx
    vmovsd  16(%r9), %xmm1             # xmm1 = s0_vy
    vmovsd  24(%r9), %xmm2             # xmm2 = s0_vz
    vmovsd  32(%r9), %xmm3             # xmm3 = s0_total_energy

    # Build conserved0_vec = [mass0, momx0, momy0, momz0]
    vmovapd %xmm14, %xmm5              # mass0
    vmulsd  %xmm14, %xmm0, %xmm6       # momx0
    vmulsd  %xmm14, %xmm1, %xmm7       # momy0
    vmulsd  %xmm14, %xmm2, %xmm8       # momz0
    vunpcklpd %xmm6, %xmm5, %xmm5      # [mass0, momx0]
    vunpcklpd %xmm8, %xmm7, %xmm7      # [momy0, momz0]
    vinsertf128 $1, %xmm7, %ymm5, %ymm5   # ymm5 = conserved0_vec

    # Load s cell
    vmovsd  (%r10), %xmm15             # xmm15 = s_density
    vmovsd  8(%r10), %xmm0             # xmm0 = s_vx
    vmovsd  16(%r10), %xmm1            # xmm1 = s_vy
    vmovsd  24(%r10), %xmm2            # xmm2 = s_vz
    vmovsd  32(%r10), %xmm4            # xmm4 = s_total_energy

    # Build conserved1_vec = [mass1, momx1, momy1, momz1]
    vmovapd %xmm15, %xmm5              # mass1
    vmulsd  %xmm15, %xmm0, %xmm6       # momx1
    vmulsd  %xmm15, %xmm1, %xmm7       # momy1
    vmulsd  %xmm15, %xmm2, %xmm8       # momz1
    vunpcklpd %xmm6, %xmm5, %xmm5      # [mass1, momx1]
    vunpcklpd %xmm8, %xmm7, %xmm7      # [momy1, momz1]
    vmovapd %xmm5, %xmm6               # copy low half to xmm6 (ymm6 low)
    vinsertf128 $1, %xmm7, %ymm6, %ymm6   # ymm6 = conserved1_vec

    # Load flux left (first 4 components: mass, momx, momy, momz)
    vmovupd (%r11), %ymm7              # ymm7 = flux_left_vec
    # Load flux right (first 4 components) at flux_left + 5*8 = 40 bytes
    vmovupd 40(%r11), %ymm8            # ymm8 = flux_right_vec

    # Flux difference for first 4 components
    vsubpd  %ymm7, %ymm8, %ymm7        # ymm7 = flux_right_vec - flux_left_vec

    # new_conserved_vec = c1*conserved0_vec + c2*conserved1_vec - c3_dt_dx * flux_diff_vec
    vmulpd  %ymm9, %ymm5, %ymm5        # ymm5 = c1 * conserved0_vec
    vmulpd  %ymm10, %ymm6, %ymm6       # ymm6 = c2 * conserved1_vec
    vaddpd  %ymm5, %ymm6, %ymm5        # ymm5 = c1*con0 + c2*con1
    vmulpd  %ymm11, %ymm7, %ymm7       # ymm7 = c3_dt_dx * flux_diff_vec
    vsubpd  %ymm7, %ymm5, %ymm8        # ymm8 = new_conserved_vec = [new_mass, new_momx, new_momy, new_momz]

    # --- Energy component (5th) ---
    # Load flux left energy (5th component, offset 32)
    vmovsd  32(%r11), %xmm0            # xmm0 = flux_left_energy
    # Load flux right energy (offset 40+32=72)
    vmovsd  72(%r11), %xmm1            # xmm1 = flux_right_energy
    vsubsd  %xmm0, %xmm1, %xmm2        # xmm2 = flux_right_energy - flux_left_energy

    # conserved0_energy = s0_density * s0_total_energy
    vmulsd  %xmm14, %xmm3, %xmm3       # xmm3 = conserved0_energy
    # conserved1_energy = s_density * s_total_energy
    vmulsd  %xmm15, %xmm4, %xmm4       # xmm4 = conserved1_energy

    # new_conserved_energy = c1*conserved0_energy + c2*conserved1_energy - c3_dt_dx * flux_diff_energy
    vmulsd  %xmm9, %xmm3, %xmm3        # xmm3 = c1 * conserved0_energy
    vmulsd  %xmm10, %xmm4, %xmm4       # xmm4 = c2 * conserved1_energy
    vaddsd  %xmm3, %xmm4, %xmm3        # xmm3 = c1*con0 + c2*con1
    vmulsd  %xmm11, %xmm2, %xmm2       # xmm2 = c3_dt_dx * flux_diff_energy
    vsubsd  %xmm2, %xmm3, %xmm3        # xmm3 = new_conserved_energy

    # Extract new_mass (first component of ymm8)
    vextractf128 $0, %ymm8, %xmm4      # xmm4 = [new_mass, new_momx]
    vmovapd %xmm4, %xmm5               # xmm5 = new_mass (low 64 bits)

    # new_density = max(new_mass, smalldens)
    vmaxsd  %xmm12, %xmm5, %xmm5       # xmm5 = new_density

    # Broadcast new_density for division
    vbroadcastsd %xmm5, %ymm9          # ymm9 = [new_dens, new_dens, new_dens, new_dens]

    # Compute velocities: divide new_conserved_vec by new_density
    vdivpd  %ymm9, %ymm8, %ymm8        # ymm8 = [1, vx, vy, vz]

    # new_total_energy_per_mass = max(new_conserved_energy / new_density, smalle)
    vdivsd  %xmm5, %xmm3, %xmm6        # xmm6 = new_conserved_energy / new_density
    vmaxsd  %xmm13, %xmm6, %xmm6       # xmm6 = new_total_energy_per_mass

    # Compute 0.5 * (vx^2 + vy^2 + vz^2)
    vmulpd  %ymm8, %ymm8, %ymm10       # ymm10 = squares: [1, vx^2, vy^2, vz^2]
    vhaddpd %ymm10, %ymm10, %ymm10     # ymm10 = [1+vx^2, 1+vx^2, vy^2+vz^2, vy^2+vz^2]
    vextractf128 $1, %ymm10, %xmm0     # xmm0 = high 128 = [vy^2+vz^2, vy^2+vz^2]
    vaddsd  %xmm0, %xmm10, %xmm10      # xmm10 = 1 + vx^2 + vy^2 + vz^2
    vextractf128 $0, %ymm8, %xmm1      # xmm1 = [1, vx]
    vsubsd  %xmm1, %xmm10, %xmm10      # subtract 1 -> vx^2+vy^2+vz^2
    vmovsd  .LC_half(%rip), %xmm0      # xmm0 = 0.5
    vmulsd  %xmm0, %xmm10, %xmm10      # xmm10 = 0.5*(vx^2+vy^2+vz^2)

    # new_internal_energy = max(new_total_energy_per_mass - 0.5*v^2, smalle)
    vsubsd  %xmm10, %xmm6, %xmm10      # xmm10 = new_total_energy - 0.5*v^2
    vmaxsd  %xmm13, %xmm10, %xmm10     # xmm10 = new_internal_energy

    # Store results to s: density, vx, vy, vz, total_energy, internal_energy
    vmovsd  %xmm5, (%r10)                      # density

    # Store vx (high 64 of low 128 of ymm8)
    vextractf128 $0, %ymm8, %xmm0              # xmm0 = [1, vx]
    vmovhpd %xmm0, 8(%r10)                     # vx

    # Store vy, vz (high 128 of ymm8)
    vextractf128 $1, %ymm8, %xmm0              # xmm0 = [vy, vz]
    vmovsd  %xmm0, 16(%r10)                    # vy
    vmovhpd %xmm0, 24(%r10)                    # vz

    vmovsd  %xmm6, 32(%r10)                    # total_energy
    vmovsd  %xmm10, 40(%r10)                   # internal_energy

    # Advance pointers
    addq    $48, %r9        # s0 += 6*8
    addq    $48, %r10       # s  += 6*8
    addq    $40, %r11       # flux_left += 5*8
    decq    %r8
    jnz     .Lloop

.Lend:
    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size spark_rkupdate, .-spark_rkupdate
