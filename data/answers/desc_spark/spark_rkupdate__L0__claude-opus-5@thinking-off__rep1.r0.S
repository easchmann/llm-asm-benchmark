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

    vdivsd  %xmm1, %xmm0, %xmm0          # r = dt/dx
    vmulsd  %xmm0, %xmm4, %xmm4          # c3r = c3*r

    vbroadcastsd %xmm2, %ymm12           # c1
    vbroadcastsd %xmm3, %ymm13           # c2
    vbroadcastsd %xmm4, %ymm14           # c3r
    vmovapd %xmm5, %xmm15                # smalldens
    vmovapd %xmm6, %xmm11                # smalle
    vmovsd  .Lhalf(%rip), %xmm10         # 0.5

    movq    %rsi, %r9                    # a  = s0
    movq    %rdx, %r10                   # b  = s
    movq    %rcx, %r11                   # fl = flux
    xorq    %r8, %r8                     # i = 0

.Lloop:
    # u0 = { a0, a0*a1, a0*a2, a0*a3, a0*a4 }
    vmovupd (%r9), %ymm0                 # a0 a1 a2 a3
    vbroadcastsd (%r9), %ymm4            # a0
    vmulpd  %ymm4, %ymm0, %ymm0
    vblendpd $1, %ymm4, %ymm0, %ymm0     # lane0 = a0
    vmovsd  32(%r9), %xmm1
    vmulsd  %xmm4, %xmm1, %xmm1          # a0*a4

    # us = { b0, b0*b1, b0*b2, b0*b3, b0*b4 }
    vmovupd (%r10), %ymm2
    vbroadcastsd (%r10), %ymm5           # b0
    vmulpd  %ymm5, %ymm2, %ymm2
    vblendpd $1, %ymm5, %ymm2, %ymm2     # lane0 = b0
    vmovsd  32(%r10), %xmm3
    vmulsd  %xmm5, %xmm3, %xmm3          # b0*b4

    # d = fr - fl
    vmovupd 40(%r11), %ymm6
    vsubpd  (%r11), %ymm6, %ymm6         # d[0..3]
    vmovsd  72(%r11), %xmm7
    vsubsd  32(%r11), %xmm7, %xmm7       # d[4]

    # u = c1*u0 + c2*us - c3r*d
    vmulpd  %ymm12, %ymm0, %ymm0
    vfmadd231pd %ymm13, %ymm2, %ymm0
    vfnmadd231pd %ymm14, %ymm6, %ymm0    # u[0..3]

    vmulsd  %xmm12, %xmm1, %xmm1
    vfmadd231sd %xmm13, %xmm3, %xmm1
    vfnmadd231sd %xmm14, %xmm7, %xmm1    # u[4]

    # rho = u[0] > smalldens ? u[0] : smalldens
    vmaxsd  %xmm15, %xmm0, %xmm8

    vbroadcastsd %xmm8, %ymm9            # rho
    vdivpd  %ymm9, %ymm0, %ymm0          # {u0/rho, vx, vy, vz}
    vdivsd  %xmm8, %xmm1, %xmm1          # e = u[4]/rho
    vmaxsd  %xmm11, %xmm1, %xmm1         # e = max(e, smalle)

    # ei = e - 0.5*(vx^2 + vy^2 + vz^2)
    vmulpd  %ymm0, %ymm0, %ymm2
    vextractf128 $1, %ymm2, %xmm3        # {vy^2, vz^2}
    vunpckhpd %xmm2, %xmm2, %xmm4        # vx^2
    vaddsd  %xmm3, %xmm4, %xmm4          # vx^2 + vy^2
    vunpckhpd %xmm3, %xmm3, %xmm5        # vz^2
    vaddsd  %xmm5, %xmm4, %xmm4          # sum
    vmulsd  %xmm10, %xmm4, %xmm4         # 0.5*sum
    vsubsd  %xmm4, %xmm1, %xmm4          # ei
    vmaxsd  %xmm11, %xmm4, %xmm4         # max(ei, smalle)

    # store: dens, vx, vy, vz, e, eint
    vblendpd $1, %ymm8, %ymm0, %ymm0     # lane0 = rho
    vmovupd %ymm0, (%r10)
    vmovsd  %xmm1, 32(%r10)
    vmovsd  %xmm4, 40(%r10)

    addq    $48, %r9
    addq    $48, %r10
    addq    $40, %r11
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lloop

.Ldone:
    vzeroupper
    ret

    .size spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 8
.Lhalf:
    .quad 0x3fe0000000000000      # 0.5
