# spark_rkupdate - rank-1 style update of hydrodynamic state cells
#
# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle)
#
# System V AMD64: n=rdi, s0=rsi, s=rdx, flux=rcx,
#                 dt=xmm0, dx=xmm1, c1=xmm2, c2=xmm3, c3=xmm4,
#                 smalldens=xmm5, smalle=xmm6

    .text
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function
spark_rkupdate:
    # r = dt / dx  (kept as scalar in ymm11's low lane, broadcast in upper lanes)
    vdivsd      %xmm1, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm11
    # broadcast multiplier constants (vector form in ymm, scalar low lane reused)
    vbroadcastsd %xmm2, %ymm8            # c1
    vbroadcastsd %xmm3, %ymm9            # c2
    vbroadcastsd %xmm4, %ymm10           # c3
    vmovupd     blendmask(%rip), %ymm12  # blend control: lane0 clear, lanes 1-3 set

.Lloop:
    # ---- u0 vector, components 0..3: [a0, a0*a1, a0*a2, a0*a3]
    vmovupd     (%rsi), %ymm0            # a[0..3]
    vbroadcastsd (%rsi), %ymm1            # a0 in all lanes
    vmulpd      %ymm1, %ymm0, %ymm2      # a0*a_v (lane0: a0*a0, discarded)
    vblendvpd   %ymm12, %ymm2, %ymm1, %ymm3   # lane0 <- a0, lanes1-3 <- a0*a_v
    vmulpd      %ymm8, %ymm3, %ymm5      # c1 * u0

    # ---- us vector, components 0..3: [b0, b0*b1, b0*b2, b0*b3]
    vmovupd     (%rdx), %ymm0            # b[0..3]
    vbroadcastsd (%rdx), %ymm1            # b0 in all lanes
    vmulpd      %ymm1, %ymm0, %ymm2
    vblendvpd   %ymm12, %ymm2, %ymm1, %ymm0
    vmulpd      %ymm9, %ymm0, %ymm1      # c2 * us
    vaddpd      %ymm1, %ymm5, %ymm2      # c1*u0 + c2*us

    # ---- flux difference, components 0..3
    vmovupd     (%rcx), %ymm0            # fl[0..3]
    vmovupd     40(%rcx), %ymm1          # fr[0..3]
    vsubpd      %ymm0, %ymm1, %ymm1      # fr - fl
    vmulpd      %ymm11, %ymm1, %ymm1     # r * (fr - fl)
    vmulpd      %ymm10, %ymm1, %ymm1     # c3 * (r*(fr-fl))  [sign of term fixed by subtract below]
    vsubpd      %ymm1, %ymm2, %ymm6      # u[0..3] = (c1*u0 + c2*us) - c3*(r*(fr-fl))

    # ---- component 4 (scalar)
    vmovsd      (%rsi), %xmm0            # a0
    vmulsd      32(%rsi), %xmm0, %xmm1   # u0[4]   = a0*a[ENER]
    vmovsd      (%rdx), %xmm3            # b0
    vmulsd      32(%rdx), %xmm3, %xmm4   # us[4]   = b0*b[ENER]
    vmulsd      %xmm8, %xmm1, %xmm1      # c1*u0[4]
    vmulsd      %xmm9, %xmm4, %xmm4      # c2*us[4]
    vmovsd      72(%rcx), %xmm2          # fr[4]
    vsubsd      32(%rcx), %xmm2, %xmm2   # fr[4] - fl[4]
    vmulsd      %xmm11, %xmm2, %xmm2     # r * d
    vmulsd      %xmm10, %xmm2, %xmm2     # c3 * (r*d)
    vaddsd      %xmm4, %xmm1, %xmm0      # c1*u0[4] + c2*us[4]
    vsubsd      %xmm2, %xmm0, %xmm7      # u[4]

    # ---- extract u[0..3] to scalar registers
    vextractf128 $0, %ymm6, %xmm0        # [u[0], u[1]]
    vextractf128 $1, %ymm6, %xmm1        # [u[2], u[3]]
    vmovsd      %xmm0, %xmm14            # u[0]
    vunpckhpd   %xmm0, %xmm0, %xmm2      # u[1]
    vmovsd      %xmm1, %xmm3             # u[2]
    vunpckhpd   %xmm1, %xmm1, %xmm15     # u[3]

    # ---- rho = max(u[0], smalldens)
    vmaxsd      %xmm5, %xmm14, %xmm14
    # ---- conserved -> primitive (divisions by rho)
    vdivsd      %xmm14, %xmm2, %xmm2     # vx
    vdivsd      %xmm14, %xmm3, %xmm3     # vy
    vdivsd      %xmm14, %xmm15, %xmm15   # vz
    vdivsd      %xmm14, %xmm7, %xmm7     # e  = u[4]/rho
    vmaxsd      %xmm7, %xmm6, %xmm7      # e  = max(smalle, e)
    vmovsd      %xmm7, 32(%rdx)          # s[ENER]

    # ---- ei = e - 0.5*(vx*vx + vy*vy + vz*vz)
    vmulsd      %xmm2, %xmm2, %xmm0      # vx*vx
    vmulsd      %xmm3, %xmm3, %xmm1      # vy*vy
    vaddsd      %xmm1, %xmm0, %xmm0
    vmulsd      %xmm15, %xmm15, %xmm1    # vz*vz
    vaddsd      %xmm1, %xmm0, %xmm0
    vmulsd      half(%rip), %xmm0, %xmm1 # 0.5 * sum
    vsubsd      %xmm1, %xmm7, %xmm4      # ei = e - 0.5*sum
    vmaxsd      %xmm4, %xmm6, %xmm4      # ei = max(smalle, ei)

    # ---- store cell state
    vmovsd      %xmm14, (%rdx)           # s[DENS]
    vmovsd      %xmm2, 8(%rdx)           # s[VELX]
    vmovsd      %xmm3, 16(%rdx)          # s[VELY]
    vmovsd      %xmm15, 24(%rdx)         # s[VELZ]
    vmovsd      %xmm4, 40(%rdx)          # s[EINT]

    # ---- advance pointers (6 doubles per cell, 5 doubles per face)
    addq        $48, %rsi
    addq        $48, %rdx
    addq        $40, %rcx
    decq        %rdi
    jnz         .Lloop

    vzeroupper
    ret

    .size   spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 32
# vblendvpd mask: lane 0 clear (take src1), lanes 1-3 all-ones (take src2)
blendmask:
    .quad   0, -1, -1, -1
half:
    .double 0.5
