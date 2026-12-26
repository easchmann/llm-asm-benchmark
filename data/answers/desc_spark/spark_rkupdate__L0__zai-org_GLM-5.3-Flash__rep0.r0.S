# spark_rkupdate -- GNU as, AT&T syntax, x86-64 (SSE2/AVX/AVX2)

    .text
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function

# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle)
# rdi = n, rsi = s0, rdx = s, rcx = flux
# xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3, xmm5 = smalldens
# smalle = 6th double argument -> on stack at 8(%rsp)

spark_rkupdate:
    # r = dt / dx
    vdivsd      %xmm1, %xmm0, %xmm0
    vxorps      %xmm15, %xmm15, %xmm15
    vsubsd      %xmm0, %xmm15, %xmm0        # xmm0 = -r  (c3 * -(r*d) == (-r*d)*c3)
    vbroadcastsd %xmm0, %ymm0               # ymm0 = -r broadcast
    vbroadcastsd %xmm2, %ymm2                # c1 broadcast
    vbroadcastsd %xmm3, %ymm3                # c2 broadcast
    vbroadcastsd %xmm4, %ymm4                # c3 broadcast
    vbroadcastsd %xmm5, %ymm5                # smalldens broadcast
    vmovsd      8(%rsp), %xmm6               # smalle
    vbroadcastsd %xmm6, %ymm6
    vbroadcastsd .Lones(%rip), %ymm14        # 1.0 in all lanes
    vbroadcastsd .Lhalf(%rip), %ymm1         # 0.5 in all lanes

.Lloop:
    # ---- vector part: v = 0..3 (mass, x-/y-/z-momentum) ----
    vmovups      (%rsi), %ymm7               # (a[DENS], a[VELX], a[VELY], a[VELZ])
    vmovups      (%rdx), %ymm10              # (b[DENS], b[VELX], b[VELY], b[VELZ])
    vbroadcastsd (%rsi), %ymm8
    vblendpd     $0x01, %ymm14, %ymm8, %ymm8 # (1, a0, a0, a0)
    vmulpd       %ymm8, %ymm7, %ymm9         # u0 = (a0, a0*a1, a0*a2, a0*a3)
    vbroadcastsd (%rdx), %ymm8
    vblendpd     $0x01, %ymm14, %ymm8, %ymm8 # (1, b0, b0, b0)
    vmulpd       %ymm8, %ymm10, %ymm10       # us = (b0, b0*b1, b0*b2, b0*b3)

    vmovups      (%rcx), %ymm12              # fl
    vmovups      40(%rcx), %ymm13            # fr
    vsubpd       %ymm12, %ymm13, %ymm13      # fr - fl
    vmulpd       %ymm0, %ymm13, %ymm13       # -(r * (fr - fl))
    vmulpd       %ymm4, %ymm13, %ymm13       # c3 * -(r * (fr - fl))
    vmulpd       %ymm2, %ymm9, %ymm9         # c1 * u0
    vmulpd       %ymm3, %ymm10, %ymm10       # c2 * us
    vaddpd       %ymm10, %ymm9, %ymm9        # c1*u0 + c2*us
    vaddpd       %ymm13, %ymm9, %ymm9        # u  (lanes: u0..u3)

    # ---- energy component: v = 4 ----
    vmovsd       (%rdx), %xmm10              # b[DENS]
    vmulsd       32(%rdx), %xmm10, %xmm10    # us[4] = b[DENS] * b[ENER]
    vmulsd       32(%rsi), %xmm7, %xmm13     # u0[4] = a[DENS] * a[ENER]
    vmovsd       72(%rcx), %xmm12            # fr[4]
    vsubsd       32(%rcx), %xmm12, %xmm12    # fr[4] - fl[4]
    vmulsd       %xmm0, %xmm12, %xmm12       # -(r * (fr[4] - fl[4]))
    vmulsd       %xmm4, %xmm12, %xmm12       # c3 * -(r * (fr[4] - fl[4]))
    vmulsd       %xmm2, %xmm13, %xmm13       # c1 * u0[4]
    vmulsd       %xmm3, %xmm10, %xmm10       # c2 * us[4]
    vaddsd       %xmm10, %xmm13, %xmm13      # c1*u0[4] + c2*us[4]
    vaddsd       %xmm12, %xmm13, %xmm13      # u[4]

    # ---- rho = max(u[0], smalldens) ----
    vpbroadcastq %xmm9, %ymm15               # u[0] in all lanes
    vmaxpd       %ymm5, %ymm15, %ymm15       # rho broadcast

    # ---- vx = u[1] / rho ----
    vpermilpd    $1, %xmm9, %xmm11           # (u1, u0)
    vdivsd       %xmm15, %xmm11, %xmm11      # (vx, ...)
    vmovsd       %xmm11, 8(%rdx)             # b[VELX] = vx
    vmulsd       %xmm11, %xmm11, %xmm11      # vx*vX

    # ---- vy = u[2] / rho ----
    vextractf128 $1, %ymm9, %xmm10           # (u2, u3)
    vpermilpd    $0, %xmm10, %xmm12          # (u2, u2)
    vdivsd       %xmm15, %xmm12, %xmm12      # (vy, ...)
    vmovsd       %xmm12, 16(%rdx)            # b[VELY] = vy
    vmulsd       %xmm12, %xmm12, %xmm12      # vy*vy

    # ---- vz = u[3] / rho ----
    vpermilpd    $1, %xmm10, %xmm10          # (u3, u2)
    vdivsd       %xmm15, %xmm10, %xmm10      # (vz, ...)
    vmovsd       %xmm10, 24(%rdx)            # b[VELZ] = vz
    vmulsd       %xmm10, %xmm10, %xmm10      # vz*vz

    # ---- e = max(u[4] / rho, smalle) ----
    vdivsd       %xmm15, %xmm13, %xmm13      # u[4] / rho
    vmaxsd       %xmm6, %xmm13, %xmm13       # e = max(e, smalle)
    vmovsd       %xmm13, 32(%rdx)            # b[ENER] = e

    # ---- ei = max(e - 0.5*(vx^2+vy^2+vz^2), smalle) ----
    vaddsd       %xmm12, %xmm11, %xmm11      # vx^2 + vy^2
    vaddsd       %xmm10, %xmm11, %xmm11      # + vz^2
    vmulsd       %xmm1, %xmm11, %xmm11       # 0.5 * (vx^2+vy^2+vz^2)
    vsubsd       %xmm11, %xmm13, %xmm10      # ei = e - 0.5*(...)
    vmaxsd       %xmm6, %xmm10, %xmm10       # ei = max(ei, smalle)
    vmovsd       %xmm10, 40(%rdx)            # b[EINT] = ei

    # ---- b[DENS] = rho ----
    vmovsd       %xmm15, (%rdx)

    # advance pointers: 6 doubles per cell, 5 doubles per face
    addq         $48, %rsi
    addq         $48, %rdx
    addq         $40, %rcx
    decq         %rdi
    jne          .Lloop

    vzeroupper
    ret

    .size   spark_rkupdate, . - spark_rkupdate

    .section .rodata
    .align 16
.Lones:
    .double 1.0
.Lhalf:
    .double 0.5
