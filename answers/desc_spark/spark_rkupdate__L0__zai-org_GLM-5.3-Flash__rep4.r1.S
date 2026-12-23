# spark_rkupdate -- GNU assembler, AT&T syntax, x86-64 Linux SysV
#
# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle)
#
# Registers on entry (System V):
#   rdi = n, rsi = s0, rdx = s, rcx = flux
#   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
#   xmm5 = smalldens, xmm6 = smalle
#
# Layout (per cell, 6 doubles): DENS, VELX, VELY, VELZ, ENER, EINT
# Flux (per face, 5 doubles):   mass, mx, my, mz, e

    .text
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function
    .p2align 4
spark_rkupdate:
    # k = -(c3 * dt / dx)   -- so that  c3 * -(r * (fr - fl)) == k * (fr - fl)
    vdivsd  %xmm1, %xmm0, %xmm7         # r = dt / dx
    vmulsd  %xmm4, %xmm7, %xmm7         # c3 * r
    vxorpd  .Lnegzero(%rip), %xmm7, %xmm7   # k = -(c3 * r)

    vbroadcastsd %xmm7, %ymm11          # kvec
    vbroadcastsd %xmm2, %ymm9           # c1 vector
    vbroadcastsd %xmm3, %ymm10          # c2 vector
    vmovupd .Lones(%rip), %ymm8         # {1,1,1,1}

    movq    %rdi, %r10                  # loop counter = n

.Lloop:
    leaq    40(%rcx), %r9               # r9 = right face (flux + 5*(i+1))

    vmovupd (%rsi), %ymm0               # a  = {d,   vx,  vy,  vz }
    vmovupd (%rdx), %ymm1               # b  = {b0,  b1,  b2,  b3 }

    # ---- u0 = {d, d*vx, d*vy, d*vz} (vector part) ----
    vextractf128 $0, %ymm0, %xmm12      # {d, vx}
    vpermilpd $0, %xmm12, %xmm12        # {d, d}
    vbroadcastsd %xmm12, %ymm12         # {d, d, d, d}
    vblendpd $1, %ymm8, %ymm12, %ymm13  # {1, d, d, d}
    vmulpd  %ymm13, %ymm0, %ymm13       # u0lo = {d, vx*d, vy*d, vz*d}
    vmulpd  %ymm9, %ymm13, %ymm13       # c1 * u0lo
    # u0[4] = d * a[4] (scalar)
    vmulsd  32(%rsi), %xmm12, %xmm12    # u04 = d * a4
    vmulsd  %xmm2, %xmm12, %xmm12       # c1 * u04

    # ---- us = {b0, b0*b1, b0*b2, b0*b3} ----
    vextractf128 $0, %ymm1, %xmm14      # {b0, b1}
    vmovsd  32(%rdx), %xmm15            # b4
    vmulsd  %xmm15, %xmm14, %xmm14      # us04 = b0 * b4
    vmulsd  %xmm3, %xmm14, %xmm14       # c2 * us04
    vaddsd  %xmm14, %xmm12, %xmm12      # u4 = c1*u0[4] + c2*us[4]

    # u4 += k * (fr[4] - fl[4])
    vmovsd  32(%r9), %xmm15             # fr4
    vsubsd  32(%rcx), %xmm15, %xmm15    # fr4 - fl4
    vmulsd  %xmm7, %xmm15, %xmm15       # k * (fr4 - fl4)
    vaddsd  %xmm15, %xmm12, %xmm12      # u4 complete

    # ---- us vector part ----
    vextractf128 $0, %ymm1, %xmm14      # {b0, b1}
    vpermilpd $0, %xmm14, %xmm14        # {b0, b0}
    vbroadcastsd %xmm14, %ymm14         # {b0, b0, b0, b0}
    vblendpd $1, %ymm8, %ymm14, %ymm14  # {1, b0, b0, b0}
    vmulpd  %ymm14, %ymm1, %ymm14       # uslo = {b0, b0*b1, b0*b2, b0*b3}
    vmulpd  %ymm10, %ymm14, %ymm14      # c2 * uslo

    # ---- flux vector part ----
    vmovupd (%r9), %ymm15               # fr[0..3]
    vsubpd  (%rcx), %ymm15, %ymm15      # fr - fl
    vmulpd  %ymm11, %ymm15, %ymm15      # k * (fr - fl)
    vaddpd  %ymm13, %ymm14, %ymm14      # c1*u0 + c2*us
    vaddpd  %ymm15, %ymm14, %ymm13      # u = {u0, u1, u2, u3}

    # ---- rho = max(u0, smalldens); divide ----
    vextractf128 $0, %ymm13, %xmm14     # {u0, u1}
    vpermilpd $0, %xmm14, %xmm14        # {u0, u0}
    vmaxsd  %xmm5, %xmm14, %xmm14       # rho = max(u0, smalldens)
    vbroadcastsd %xmm14, %ymm14         # {rho, rho, rho, rho}
    vdivpd  %ymm14, %ymm13, %ymm13      # {u0/rho, vx, vy, vz}
    vblendpd $1, %ymm14, %ymm13, %ymm13 # lane0 = rho
    vmovupd %ymm13, (%rdx)              # store b[DENS..VELZ]

    # ---- kinetic energy = vx^2 + vy^2 + vz^2 ----
    vmulpd  %ymm13, %ymm13, %ymm15      # {rho^2, vx^2, vy^2, vz^2}
    vextractf128 $0, %ymm15, %xmm0      # {rho^2, vx^2}
    vpermilpd $3, %xmm0, %xmm1          # {vx^2, vx^2}
    vextractf128 $1, %ymm15, %xmm4      # {vy^2, vz^2}
    vpermilpd $1, %xmm4, %xmm13         # {vz^2, ..}
    vpermilpd $0, %xmm4, %xmm4          # {vy^2, vy^2}
    vaddsd  %xmm4, %xmm1, %xmm1         # vx^2 + vy^2
    vaddsd  %xmm13, %xmm1, %xmm1        # + vz^2
    vmulsd  .Lhalf(%rip), %xmm1, %xmm1  # 0.5 * ke

    # ---- e = u4 / rho, clamped to smalle ----
    vdivsd  %xmm14, %xmm12, %xmm12      # e = u4 / rho
    vmaxsd  %xmm6, %xmm12, %xmm12       # e = max(e, smalle)
    vmovsd  %xmm12, 32(%rdx)            # b[ENER] = e

    # ---- ei = e - 0.5*ke, clamped to smalle ----
    vsubsd  %xmm1, %xmm12, %xmm15       # ei = e - 0.5 * ke
    vmaxsd  %xmm6, %xmm15, %xmm15       # ei = max(ei, smalle)
    vmovsd  %xmm15, 40(%rdx)            # b[EINT] = ei

    addq    $48, %rsi                   # next cell in s0
    addq    $48, %rdx                   # next cell in s
    addq    $40, %rcx                   # next left face
    decq    %r10
    jne     .Lloop

    vzeroupper
    ret

    # .size must appear while still in .text so that '.' - symbol is constant
    .size spark_rkupdate, . - spark_rkupdate

    .section .rodata
    .align 32
.Lones:
    .quad 0x3FF0000000000000, 0x3FF0000000000000
    .quad 0x3FF0000000000000, 0x3FF0000000000000
.Lnegzero:
    .quad 0x8000000000000000, 0x8000000000000000
.Lhalf:
    .quad 0x3FE0000000000000            # 0.5
