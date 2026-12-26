.section .rodata
.align 16
signbit: .quad 0x8000000000000000
half:    .quad 0x3fe0000000000000   # 0.5

.section .text
.globl spark_rkupdate
.type spark_rkupdate, @function
spark_rkupdate:
    # rdi = n, rsi = s0, rdx = s, rcx = flux
    # xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3
    # xmm5 = smalldens, xmm6 = smalle

    # Compute r = dt / dx
    vdivsd  %xmm1, %xmm0, %xmm0          # xmm0 = r

    # Save scalar constants
    vmovsd  %xmm2, %xmm12                # c1
    vmovsd  %xmm3, %xmm13                # c2
    # factor = -c3 * r
    vmulsd  %xmm0, %xmm4, %xmm4          # xmm4 = c3 * r
    vxorpd  signbit(%rip), %xmm4, %xmm4  # negate
    vmovsd  %xmm4, %xmm14                # factor

    # Broadcast constants to YMM
    vbroadcastsd %xmm12, %ymm4           # c1_vec
    vbroadcastsd %xmm13, %ymm5           # c2_vec
    vbroadcastsd %xmm14, %ymm6           # factor_vec
    vbroadcastsd %xmm5,  %ymm7           # smalldens_vec
    vmovsd  half(%rip), %xmm15           # 0.5

    # Main loop
.Lloop:
    # Load s0 cell (density, vx, vy, vz)
    vmovupd (%rsi), %ymm0
    vmovsd  32(%rsi), %xmm8              # energy0

    # Compute u0_vec = [d0, d0*vx0, d0*vy0, d0*vz0]
    vextractf128 $0, %ymm0, %xmm1
    vmovq   %xmm1, %xmm1                 # d0
    vbroadcastsd %xmm1, %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vextractf128 $0, %ymm0, %xmm2
    vmovsd  %xmm1, %xmm2
    vinsertf128 $0, %xmm2, %ymm0, %ymm0

    # u0_energy = d0 * energy0
    vmulsd  %xmm1, %xmm8, %xmm8

    # Load s cell (us)
    vmovupd (%rdx), %ymm1
    vmovsd  32(%rdx), %xmm9              # energy1

    # Compute us_vec
    vextractf128 $0, %ymm1, %xmm2
    vmovq   %xmm2, %xmm2                 # d1
    vbroadcastsd %xmm2, %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vextractf128 $0, %ymm1, %xmm3
    vmovsd  %xmm2, %xmm3
    vinsertf128 $0, %xmm3, %ymm1, %ymm1

    # us_energy = d1 * energy1
    vmulsd  %xmm2, %xmm9, %xmm9

    # Load flux left face
    vmovupd (%rcx), %ymm2
    vmovsd  32(%rcx), %xmm10             # fl_energy

    # Load flux right face
    vmovupd 40(%rcx), %ymm3
    vmovsd  72(%rcx), %xmm11             # fr_energy

    # u_vec = c1*u0_vec + c2*us_vec + factor*(fr_vec - fl_vec)
    vmulpd  %ymm4, %ymm0, %ymm8          # c1 * u0_vec
    vmulpd  %ymm5, %ymm1, %ymm9          # c2 * us_vec
    vaddpd  %ymm9, %ymm8, %ymm8
    vsubpd  %ymm2, %ymm3, %ymm9          # fr_vec - fl_vec
    vmulpd  %ymm6, %ymm9, %ymm9          # factor * (fr - fl)
    vaddpd  %ymm9, %ymm8, %ymm8          # u_vec in ymm8

    # u_energy scalar
    vmulsd  %xmm12, %xmm8, %xmm8         # c1 * u0_energy
    vmulsd  %xmm13, %xmm9, %xmm9         # c2 * us_energy
    vaddsd  %xmm9, %xmm8, %xmm8
    vsubsd  %xmm10, %xmm11, %xmm11       # fr_energy - fl_energy
    vmulsd  %xmm14, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm8, %xmm8         # u_energy in xmm8

    # rho = max(u_vec[0], smalldens)
    vextractf128 $0, %ymm8, %xmm0
    vmovsd  %xmm0, %xmm0                 # u[0]
    vmaxsd  %xmm5, %xmm0, %xmm0          # rho = max(u[0], smalldens)

    # Broadcast rho for division
    vbroadcastsd %xmm0, %ymm9

    # Velocities: divide u_vec by rho -> [1, vx, vy, vz]
    vdivpd  %ymm9, %ymm8, %ymm8

    # e = u_energy / rho
    vdivsd  %xmm0, %xmm8, %xmm8
    vmaxsd  %xmm6, %xmm8, %xmm8          # e = max(e, smalle)
    vmovsd  %xmm8, %xmm7                 # save e in xmm7

    # Extract vx, vy, vz for v_sq
    vextractf128 $0, %ymm8, %xmm8        # [1, vx]
    vextractf128 $1, %ymm8, %xmm9        # [vy, vz]
    vshufpd $1, %xmm8, %xmm8, %xmm8      # [vx, 1] -> vx in low
    vshufpd $1, %xmm9, %xmm9, %xmm10     # [vz, vy] -> vz in low

    # v_sq = vx^2 + vy^2 + vz^2
    vmulsd  %xmm8, %xmm8, %xmm8          # vx^2
    vmulsd  %xmm9, %xmm9, %xmm9          # vy^2
    vmulsd  %xmm10, %xmm10, %xmm10       # vz^2
    vaddsd  %xmm9, %xmm8, %xmm8
    vaddsd  %xmm10, %xmm8, %xmm8
    vmulsd  %xmm15, %xmm8, %xmm8         # 0.5 * v_sq

    # ei = e - 0.5*v_sq
    vsubsd  %xmm8, %xmm7, %xmm11         # ei
    vmaxsd  %xmm6, %xmm11, %xmm11        # ei = max(ei, smalle)

    # Store first 4 components: [rho, vx, vy, vz]
    vextractf128 $0, %ymm8, %xmm10       # [1, vx] (ymm8 unchanged)
    vmovsd  %xmm0, %xmm10                # [rho, vx]
    vinsertf128 $0, %xmm10, %ymm8, %ymm8
    vmovupd %ymm8, (%rdx)

    # Store e and ei
    vmovsd  %xmm7, %xmm8                 # e
    vmovsd  %xmm11, %xmm9                # ei
    vunpcklpd %xmm9, %xmm8, %xmm8        # [e, ei]
    vmovupd %xmm8, 32(%rdx)

    # Next cell
    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jnz     .Lloop

    ret
.size spark_rkupdate, .-spark_rkupdate
