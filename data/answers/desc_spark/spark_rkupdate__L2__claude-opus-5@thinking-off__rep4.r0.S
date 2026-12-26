    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle)
#
# rdi = n
# rsi = s0
# rdx = s
# rcx = flux
# xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
# xmm5 = smalldens, xmm6 = smalle

spark_rkupdate:
    testq   %rdi, %rdi
    jle     .Ldone

    # theta = c3 * dt
    vmulsd  %xmm0, %xmm4, %xmm4          # xmm4 = theta = c3*dt
    # scale = theta / dx  (we use U = a*U0 + b*Us - (theta/dx)*(F+ - F-))
    vdivsd  %xmm1, %xmm4, %xmm4          # xmm4 = theta/dx

    vbroadcastsd %xmm2, %ymm12           # a
    vbroadcastsd %xmm3, %ymm13           # b
    vbroadcastsd %xmm4, %ymm14           # theta/dx
    vmovapd %xmm5, %xmm10                # smalldens (scalar)
    vmovapd %xmm6, %xmm11                # smalle    (scalar)

    # half = 0.5
    vmovsd  .Lhalf(%rip), %xmm15

    xorq    %r8, %r8                     # i = 0

.Lloop:
    # ---- load s0 cell: rho0, vx0, vy0, vz0, q0 ----
    vmovsd   0(%rsi), %xmm7              # rho0
    vmovupd  8(%rsi), %ymm0              # vx0, vy0, vz0, q0
    vbroadcastsd %xmm7, %ymm8
    vmulpd   %ymm8, %ymm0, %ymm0         # rho0*(vx,vy,vz,q) = conservative 4-vector

    # ---- load s cell: rhos, vxs, vys, vzs, qs ----
    vmovsd   0(%rdx), %xmm9              # rhos
    vmovupd  8(%rdx), %ymm1              # vxs, vys, vzs, qs
    vbroadcastsd %xmm9, %ymm2
    vmulpd   %ymm2, %ymm1, %ymm1

    # ---- U = a*U0 + b*Us (4-vector part: m, E) ----
    vmulpd   %ymm12, %ymm0, %ymm0
    vmulpd   %ymm13, %ymm1, %ymm1
    vaddpd   %ymm1, %ymm0, %ymm0         # ymm0 = a*m0|E0 + b*ms|Es

    # ---- scalar density part ----
    vmulsd   %xmm12, %xmm7, %xmm7
    vmulsd   %xmm13, %xmm9, %xmm9
    vaddsd   %xmm9, %xmm7, %xmm7         # rho~ (without flux term)

    # ---- flux difference: faces i (left) and i+1 (right) ----
    # left  face base  = flux + 40*i
    # right face base  = flux + 40*i + 40
    vmovsd   0(%rcx),  %xmm2             # F-_mass
    vmovupd  8(%rcx),  %ymm3             # F-_momx..F-_energy
    vmovsd   40(%rcx), %xmm4             # F+_mass
    vmovupd  48(%rcx), %ymm5             # F+_momx..F+_energy

    vsubsd   %xmm2, %xmm4, %xmm4         # dF mass
    vsubpd   %ymm3, %ymm5, %ymm5         # dF vector

    # U -= (theta/dx) * dF
    vmulsd   %xmm14, %xmm4, %xmm4
    vsubsd   %xmm4, %xmm7, %xmm7         # rho~
    vmulpd   %ymm14, %ymm5, %ymm5
    vsubpd   %ymm5, %ymm0, %ymm0         # m~ (3) and E~ (1)

    # ---- rho+ = max(rho~, smalldens) ----
    vmaxsd   %xmm10, %xmm7, %xmm7        # rho+

    # ---- u+ = m~/rho+ ; q+_raw = E~/rho+ ----
    vbroadcastsd %xmm7, %ymm8
    vdivpd   %ymm8, %ymm0, %ymm0         # [ux, uy, uz, qraw]

    # ---- q+ = max(smalle, qraw) ----
    vextractf128 $1, %ymm0, %xmm1        # [qraw, uz]
    vunpckhpd %xmm1, %xmm1, %xmm2        # xmm2 = qraw (low)
    vmaxsd   %xmm11, %xmm2, %xmm2        # q+

    # ---- k+ = 0.5*(ux^2+uy^2+uz^2) ----
    # low 128 of ymm0: [ux, uy]; xmm1 low = uz
    vmovapd  %xmm0, %xmm3                # [ux, uy]
    vmulpd   %xmm3, %xmm3, %xmm3         # [ux^2, uy^2]
    vunpckhpd %xmm3, %xmm3, %xmm4        # uy^2
    vaddsd   %xmm4, %xmm3, %xmm3         # ux^2+uy^2
    vmulsd   %xmm1, %xmm1, %xmm4         # uz^2
    vaddsd   %xmm4, %xmm3, %xmm3
    vmulsd   %xmm15, %xmm3, %xmm3        # k+

    # ---- e+ = max(smalle, q+ - k+) ----
    vsubsd   %xmm3, %xmm2, %xmm3
    vmaxsd   %xmm11, %xmm3, %xmm3        # e+

    # ---- store rho+, ux, uy, uz, q+, e+ ----
    vmovsd   %xmm7, 0(%rdx)
    vmovupd  %xmm0, 8(%rdx)              # ux, uy
    vmovsd   %xmm1, 24(%rdx)             # uz
    vmovsd   %xmm2, 32(%rdx)             # q+
    vmovsd   %xmm3, 40(%rdx)             # e+

    addq     $48, %rsi
    addq     $48, %rdx
    addq     $40, %rcx
    incq     %r8
    cmpq     %rdi, %r8
    jl       .Lloop

    vzeroupper
.Ldone:
    ret

    .size spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 8
.Lhalf:
    .quad 0x3fe0000000000000      # 0.5
