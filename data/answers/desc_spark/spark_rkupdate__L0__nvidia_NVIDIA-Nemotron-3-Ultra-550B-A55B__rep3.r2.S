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

    # Save scalar constants to high XMM registers
    vmovq   %xmm2, %xmm12                # c1
    vmovq   %xmm3, %xmm13                # c2
    # factor = -c3 * r
    vmulsd  %xmm0, %xmm4, %xmm4          # xmm4 = c3 * r
    vxorpd  signbit(%rip), %xmm4, %xmm4  # negate
    vmovq   %xmm4, %xmm14                # factor
    vmovq   %xmm5, %xmm15                # smalldens
    vmovq   half(%rip), %xmm2            # 0.5 in xmm2

    # Broadcast constants to YMM
    vbroadcastsd %xmm12, %ymm4           # c1_vec
    vbroadcastsd %xmm13, %ymm5           # c2_vec
    vbroadcastsd %xmm14, %ymm6           # factor_vec
    vbroadcastsd %xmm15, %ymm7           # smalldens_vec

.Lloop:
    # Load s0 cell (density, vx, vy, vz) -> ymm0
    vmovupd (%rsi), %ymm0
    # Load energy0 -> xmm9
    vmovq   32(%rsi), %xmm9

    # Compute u0_vec = [d0, d0*vx0, d0*vy0, d0*vz0] in ymm0
    vextractf128 $0, %ymm0, %xmm10       # [d0, vx0]
    vmovq   %xmm10, %xmm11               # d0
    vbroadcastsd %xmm11, %ymm11          # [d0,d0,d0,d0]
    vmulpd  %ymm11, %ymm0, %ymm0         # [d0^2, d0*vx0, d0*vy0, d0*vz0]
    vblendpd $1, %ymm11, %ymm0, %ymm0    # [d0, d0*vx0, d0*vy0, d0*vz0]

    # u0_energy = d0 * energy0
    vmulsd  %xmm11, %xmm9, %xmm9

    # Load s cell (us) -> ymm1
    vmovupd (%rdx), %ymm1
    vmovq   32(%rdx), %xmm10             # energy1

    # Compute us_vec
    vextractf128 $0, %ymm1, %xmm11       # [d1, vx1]
    vmovq   %xmm11, %xmm11               # d1
    vbroadcastsd %xmm11, %ymm11
    vmulpd  %ymm11, %ymm1, %ymm1
    vblendpd $1, %ymm11, %ymm1, %ymm1

    # us_energy = d1 * energy1
    vmulsd  %xmm11, %xmm10, %xmm10

    # Load flux left face -> ymm2, xmm11
    vmovupd (%rcx), %ymm2
    vmovq   32(%rcx), %xmm11

    # Load flux right face -> ymm3, xmm0
    vmovupd 40(%rcx), %ymm3
    vmovq   72(%rcx), %xmm0              # fr_energy

    # u_vec = c1*u0_vec + c2*us_vec + factor*(fr_vec - fl_vec)  in ymm9
    vmulpd  %ymm4, %ymm0, %ymm9          # c1 * u0_vec
    vmulpd  %ymm5, %ymm1, %ymm1          # c2 * us_vec (overwrite us_vec)
    vaddpd  %ymm1, %ymm9, %ymm9
    vsubpd  %ymm2, %ymm3, %ymm1          # fr_vec - fl_vec (reuse ymm1)
    vmulpd  %ymm6, %ymm1, %ymm1          # factor * (fr - fl)
    vaddpd  %ymm1, %ymm9, %ymm9          # u_vec in ymm9

    # u_energy scalar in xmm9
    vmulsd  %xmm12, %xmm9, %xmm9         # c1 * u0_energy
    vmulsd  %xmm13, %xmm10, %xmm10       # c2 * us_energy
    vaddsd  %xmm10, %xmm9, %xmm9
    vsubsd  %xmm11, %xmm0, %xmm1         # fr_energy - fl_energy (use xmm1 as temp)
    vmulsd  %xmm14, %xmm1, %xmm1         # factor * (fr_energy - fl_energy)
    vaddsd  %xmm1, %xmm9, %xmm9          # u_energy in xmm9

    # rho = max(u_vec[0], smalldens)
    vextractf128 $0, %ymm9, %xmm0        # [u0, u1]
    vmovq   %xmm0, %xmm0                 # u0 (low 64 bits)
    vmaxsd  %xmm15, %xmm0, %xmm0         # rho = max(u0, smalldens)

    # Broadcast rho for division
    vbroadcastsd %xmm0, %ymm8            # rho_vec

    # Velocities: divide u_vec by rho -> [1, vx, vy, vz]
    vdivpd  %ymm8, %ymm9, %ymm9

    # e = u_energy / rho
    vdivsd  %xmm0, %xmm9, %xmm9          # e
    vmaxsd  %xmm6, %xmm9, %xmm9          # e = max(e, smalle)

    # Extract vx, vy, vz for v_sq
    # ymm9 = [1, vx, vy, vz]
    vextractf128 $0, %ymm9, %xmm10       # [1, vx]
    vextractf128 $1, %ymm9, %xmm11       # [vy, vz]
    # Get vx
    vshufpd $1, %xmm10, %xmm10, %xmm10   # [vx, vx]
    # Get vz then vy (preserve vz before overwriting xmm11)
    vshufpd $1, %xmm11, %xmm11, %xmm1    # vz -> xmm1
    vshufpd $0, %xmm11, %xmm11, %xmm11   # vy -> xmm11

    # v_sq = vx^2 + vy^2 + vz^2
    vmulsd  %xmm10, %xmm10, %xmm10       # vx^2
    vmulsd  %xmm11, %xmm11, %xmm11       # vy^2
    vmulsd  %xmm1, %xmm1, %xmm1          # vz^2
    vaddsd  %xmm11, %xmm10, %xmm10
    vaddsd  %xmm1, %xmm10, %xmm10
    vmulsd  %xmm2, %xmm10, %xmm10        # 0.5 * v_sq (xmm2 = 0.5)

    # ei = e - 0.5*v_sq
    vsubsd  %xmm10, %xmm9, %xmm10        # ei
    vmaxsd  %xmm6, %xmm10, %xmm10        # ei = max(ei, smalle)

    # Store first 4 components: [rho, vx, vy, vz]
    # ymm9 is [1, vx, vy, vz], ymm8 is [rho, rho, rho, rho]
    vblendpd $1, %ymm8, %ymm9, %ymm9     # [rho, vx, vy, vz]
    vmovupd %ymm9, (%rdx)

    # Store e and ei
    # xmm9 = e, xmm10 = ei
    vunpcklpd %xmm10, %xmm9, %xmm9       # [e, ei]
    vmovupd %xmm9, 32(%rdx)

    # Next cell
    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jnz     .Lloop

    ret
.size spark_rkupdate, .-spark_rkupdate
