    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle)
#
# rdi = n, rsi = s0, rdx = s, rcx = flux
# xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
# xmm5 = smalldens, xmm6 = smalle

spark_rkupdate:
    testq   %rdi, %rdi
    jle     .Ldone

    # coeff = -c3*dt/dx
    vdivsd  %xmm1, %xmm0, %xmm0         # dt/dx
    vmulsd  %xmm4, %xmm0, %xmm0         # c3*dt/dx
    vxorpd  %xmm7, %xmm7, %xmm7
    vsubsd  %xmm0, %xmm7, %xmm7         # -c3*dt/dx  -> xmm7 = coeff

    # broadcast scalars
    vbroadcastsd %xmm2, %ymm12          # c1
    vbroadcastsd %xmm3, %ymm13          # c2
    vbroadcastsd %xmm7, %ymm14          # coeff
    # keep smalldens in xmm5, smalle in xmm6
    vmovsd  .LC_half(%rip), %xmm15      # 0.5

.Lloop:
    # ---- load s0 cell: rho0, vx0, vy0, vz0, E0 ----
    vmovsd   0(%rsi), %xmm0             # rho0
    vbroadcastsd 0(%rsi), %ymm8         # rho0 x4
    vmovupd  8(%rsi), %ymm9             # vx0,vy0,vz0,E0
    vmulpd   %ymm8, %ymm9, %ymm9        # rho0*vx0 ... rho0*E0  => U0[1..4]

    # ---- load s cell ----
    vmovsd   0(%rdx), %xmm1             # rho
    vbroadcastsd 0(%rdx), %ymm10        # rho x4
    vmovupd  8(%rdx), %ymm11            # vx,vy,vz,E
    vmulpd   %ymm10, %ymm11, %ymm11     # rho*vx ... rho*E   => Us[1..4]

    # ---- flux differences ----
    # component 0 (scalar) and components 1..4 (ymm)
    vmovsd   40(%rcx), %xmm2            # flux[i+1][0]
    vsubsd   0(%rcx), %xmm2, %xmm2      # d0
    vmovupd  48(%rcx), %ymm3            # flux[i+1][1..4]
    vsubpd   8(%rcx), %ymm3, %ymm3      # d1..d4

    # ---- W[0] (scalar) ----
    vmulsd   %xmm12, %xmm0, %xmm0       # c1*rho0
    vmulsd   %xmm13, %xmm1, %xmm1       # c2*rho
    vaddsd   %xmm1, %xmm0, %xmm0
    vmulsd   %xmm14, %xmm2, %xmm2
    vaddsd   %xmm2, %xmm0, %xmm0        # W0

    # ---- W[1..4] ----
    vmulpd   %ymm12, %ymm9, %ymm9
    vmulpd   %ymm13, %ymm11, %ymm11
    vaddpd   %ymm11, %ymm9, %ymm9
    vmulpd   %ymm14, %ymm3, %ymm3
    vaddpd   %ymm3, %ymm9, %ymm9        # W1..W4

    # ---- rho' = max(W0, smalldens) ----
    vmaxsd   %xmm5, %xmm0, %xmm0        # rho'
    vmovsd   %xmm0, 0(%rdx)

    # inv = 1/rho'
    vbroadcastsd %xmm0, %ymm1
    vdivpd   %ymm1, %ymm9, %ymm9        # W1/rho', W2/rho', W3/rho', W4/rho'

    # vx',vy',vz' in low 3 lanes; E_raw in lane 3
    vextractf128 $1, %ymm9, %xmm2       # [vz', Eraw]
    vmovhlps %xmm2, %xmm2, %xmm3        # xmm3 low = Eraw
    vmaxsd   %xmm6, %xmm3, %xmm3        # E' = max(Eraw, smalle)

    # store vx', vy', vz'
    vmovupd  %xmm9, 8(%rdx)             # vx', vy'
    vmovsd   %xmm2, 24(%rdx)            # vz'
    vmovsd   %xmm3, 32(%rdx)            # E'

    # kinetic = 0.5*(vx^2+vy^2+vz^2)
    vmulpd   %xmm9, %xmm9, %xmm4        # vx^2, vy^2
    vmulsd   %xmm2, %xmm2, %xmm1        # vz^2
    vunpckhpd %xmm4, %xmm4, %xmm0       # vy^2
    vaddsd   %xmm0, %xmm4, %xmm4        # vx^2+vy^2
    vaddsd   %xmm1, %xmm4, %xmm4        # sum
    vmulsd   %xmm15, %xmm4, %xmm4       # 0.5*sum

    vsubsd   %xmm4, %xmm3, %xmm3        # E' - ke
    vmaxsd   %xmm6, %xmm3, %xmm3        # e'
    vmovsd   %xmm3, 40(%rdx)

    addq     $48, %rsi
    addq     $48, %rdx
    addq     $40, %rcx
    decq     %rdi
    jne      .Lloop

.Ldone:
    vzeroupper
    ret

    .size spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 8
.LC_half:
    .quad 0x3fe0000000000000     /* 0.5 */
