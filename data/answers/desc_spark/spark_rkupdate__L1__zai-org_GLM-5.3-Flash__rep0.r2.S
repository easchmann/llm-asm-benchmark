# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle)
#
# System V AMD64, GNU assembler, AT&T syntax.
# Register map on entry:
#   %rdi = n, %rsi = s0, %rdx = s, %rcx = flux
#   %xmm0 = dt, %xmm1 = dx, %xmm2 = c1, %xmm3 = c2, %xmm4 = c3
#   %xmm5 = smalldens, %xmm6 = smalle
#
# State per cell: 6 doubles: rho, vx, vy, vz, E, e
# Flux per face: 5 doubles: mass, mx, my, mz, energy (40 bytes per face)
#
# Loop-invariant registers:
#   %ymm10 = (1,1,1,1)
#   %ymm11 = bc(c1), %ymm12 = bc(c2), %ymm13 = bc(c3*dt/dx)
#   %ymm14 = bc(smalldens), %ymm15 = bc(smalle)

    .text
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function
    .align  16
spark_rkupdate:
    # q = dt/dx ; a = c3*q   (flux difference is taken as fL - fR,
    #                          so the sign flip of -dt/dx is absorbed)
    vdivsd       %xmm1, %xmm0, %xmm0          # %xmm0 = dt/dx
    vmulsd       %xmm0, %xmm4, %xmm4          # %xmm4 = c3 * (dt/dx)

    vmovsd       .Lone(%rip), %xmm7           # 1.0
    vbroadcastsd %xmm4, %ymm13                # bc(a)
    vbroadcastsd %xmm2, %ymm11                # bc(c1)
    vbroadcastsd %xmm3, %ymm12                # bc(c2)
    vbroadcastsd %xmm5, %ymm14                # bc(smalldens)
    vbroadcastsd %xmm6, %ymm15                # bc(smalle)
    vbroadcastsd %xmm7, %ymm10                # (1,1,1,1)

.Lloop:
    # ---- s0 cell: U0 = (rho0, rho0*vx0, rho0*vy0, rho0*vz0), rho0*E0
    vmovupd      (%rsi), %ymm0                # rho0, vx0, vy0, vz0
    vbroadcastsd %xmm0, %ymm8                 # bc(rho0)
    vblendpd     $0x0e, %ymm0, %ymm10, %ymm1  # (1, vx0, vy0, vz0)
    vmulpd       %ymm1, %ymm8, %ymm1          # U0[0..3]
    vmovsd       32(%rsi), %xmm9              # E0
    vmulsd       %xmm9, %xmm8, %xmm9          # U0[4] = rho0*E0

    # ---- s cell: Us = (rho, rho*vx, rho*vy, rho*vz), rho*E
    #      (reads rho..vz and E of s; internal energy is not touched)
    vmovupd      (%rdx), %ymm2                # rho, vx, vy, vz
    vbroadcastsd %xmm2, %ymm8                 # bc(rho)
    vblendpd     $0x0e, %ymm2, %ymm10, %ymm3  # (1, vx, vy, vz)
    vmulpd       %ymm3, %ymm8, %ymm3          # Us[0..3]
    vmovsd       32(%rdx), %xmm5              # E (of s)
    vmulsd       %xmm5, %xmm8, %xmm5          # Us[4] = rho*E

    # ---- flux difference, components 0..3: fL - fR
    vmovupd      (%rcx), %ymm4                # fL[0..3]
    vmovupd      40(%rcx), %ymm7              # fR[0..3]
    vsubpd       %ymm7, %ymm4, %ymm4          # fL[0..3] - fR[0..3]

    # ---- W[0..3] = c1*U0 + c2*Us + a*(fL - fR)
    vmulpd       %ymm1, %ymm11, %ymm0         # c1*U0
    vmulpd       %ymm3, %ymm12, %ymm2         # c2*Us
    vaddpd       %ymm2, %ymm0, %ymm0
    vmulpd       %ymm4, %ymm13, %ymm4         # a*(fL-fR)
    vaddpd       %ymm4, %ymm0, %ymm0          # W[0..3]

    # ---- energy component: W[4] = c1*U0[4] + c2*Us[4] + a*(fL4 - fR4)
    vmovsd       32(%rcx), %xmm4              # fL[4]
    vsubsd       72(%rcx), %xmm4, %xmm4       # fL[4] - fR[4]
    vmulsd       %xmm9, %xmm11, %xmm9         # c1*U0[4]
    vmulsd       %xmm5, %xmm12, %xmm5         # c2*Us[4]
    vmulsd       %xmm4, %xmm13, %xmm4         # a*(fL4-fR4)
    vaddsd       %xmm9, %xmm4, %xmm4
    vaddsd       %xmm5, %xmm4, %xmm4          # W[4]

    # ---- rho' = max(W[0], smalldens)
    vmovapd      %xmm0, %xmm6                 # W[0]
    vmaxsd       %xmm14, %xmm6, %xmm6         # rho'
    vbroadcastsd %xmm6, %ymm7
    vdivpd       %ymm7, %ymm0, %ymm0          # W[k]/rho' (all lanes; lane0 unused)

    # ---- E' = max(W[4]/rho', smalle)
    vdivsd       %xmm6, %xmm4, %xmm8
    vmaxsd       %xmm15, %xmm8, %xmm8         # E'

    # ---- velocities: vx' = W[1]/rho', (vy', vz') = W[2..3]/rho'
    vextractf128 $0x0, %ymm0, %xmm7           # (W0/rho', W1/rho')
    vmovhlps     %xmm7, %xmm7, %xmm7          # vx'
    vmovapd      %xmm7, %xmm1                 # save vx' before squaring
    vmulsd       %xmm7, %xmm7, %xmm7          # vx'^2
    vextractf128 $0x1, %ymm0, %xmm9           # (vy', vz')

    # ---- e' = max(E' - 0.5*(vx'^2 + vy'^2 + vz'^2), smalle)
    vmulpd       %xmm9, %xmm9, %xmm2          # vy'^2, vz'^2
    vhaddpd      %xmm2, %xmm2, %xmm2          # vy'^2 + vz'^2 (both lanes)
    vaddsd       %xmm7, %xmm2, %xmm2          # vx'^2 + vy'^2 + vz'^2
    vmulsd       .Lhalf(%rip), %xmm2, %xmm2   # 0.5 * sum of squares
    vsubsd       %xmm2, %xmm8, %xmm2          # E' - 0.5*sum
    vmaxsd       %xmm15, %xmm2, %xmm2         # e'

    # ---- store cell i
    vmovsd       %xmm6, (%rdx)                # rho'
    vmovsd       %xmm1, 8(%rdx)               # vx' (original, not squared)
    vmovlpd      %xmm9, 16(%rdx)              # vy'
    vmovhpd      %xmm9, 24(%rdx)              # vz'
    vmovsd       %xmm8, 32(%rdx)              # E'
    vmovsd       %xmm2, 40(%rdx)              # e'

    add          $48, %rsi                    # advance s0
    add          $48, %rdx                    # advance s
    add          $40, %rcx                    # advance flux (face i)
    dec          %rdi
    jne          .Lloop

    vzeroupper
    ret

    .size   spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 16
.Lone:
    .double 1.0
.Lhalf:
    .double 0.5
