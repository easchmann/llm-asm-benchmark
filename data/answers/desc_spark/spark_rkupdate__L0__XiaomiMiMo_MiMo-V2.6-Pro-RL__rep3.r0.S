# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle)
#
# GNU assembler, AT&T syntax, x86-64 Linux, System V AMD64 ABI.
#
# args:  rdi=n  rsi=s0  rdx=s  rcx=flux
#        xmm0=dt  xmm1=dx  xmm2=c1  xmm3=c2  xmm4=c3  xmm5=smalldens  xmm6=smalle
#
# s0, s : 6 doubles/cell : DENS,VELX,VELY,VELZ,ENER,EINT   (stride 48)
# flux  : 5 doubles/face : mass,x-mom,y-mom,z-mom,energy   (stride 40)

    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function
    .p2align 4

spark_rkupdate:
    # r = dt / dx
    vdivsd  %xmm1, %xmm0, %xmm7          # xmm7 = dt/dx

    # constant broadcasts (kept untouched for the whole loop)
    vbroadcastsd %xmm7,  %ymm8           # ymm8  = r
    vbroadcastsd %xmm2,  %ymm9           # ymm9  = c1
    vbroadcastsd %xmm3,  %ymm10          # ymm10 = c2
    vbroadcastsd %xmm4,  %ymm11          # ymm11 = c3
    vbroadcastsd %xmm5,  %ymm12          # ymm12 = smalldens   (lane0 used for vmaxsd)
    vbroadcastsd %xmm6,  %ymm13          # ymm13 = smalle      (lane0 used for vmaxsd)

    testq   %rdi, %rdi
    jle     .Ldone

.Lloop:
    # ---------------------------------------------------------------
    # u0[5] from s0   (u0[0]=a0, u0[v]=a0*a[v] for v=1..4)
    # ---------------------------------------------------------------
    vmovupd     0(%rsi), %ymm0           # a[0..3]
    vbroadcastsd 0(%rsi), %ymm2          # a0
    vmovsd      32(%rsi), %xmm5          # a4

    vmulpd      %ymm2, %ymm0, %ymm3      # [a0*a0, a0*a1, a0*a2, a0*a3]
    vblendpd    $1, %ymm2, %ymm3, %ymm3  # u0[0..3] = [a0, a0*a1, a0*a2, a0*a3]
    vmulsd      %xmm2, %xmm5, %xmm5      # u0[4] = a0 * a4

    # ---------------------------------------------------------------
    # us[5] from s    (us[0]=b0, us[v]=b0*b[v] for v=1..4)
    # ---------------------------------------------------------------
    vmovupd     0(%rdx), %ymm0           # b[0..3]
    vbroadcastsd 0(%rdx), %ymm2          # b0
    vmovsd      32(%rdx), %xmm6          # b4

    vmulpd      %ymm2, %ymm0, %ymm4      # [b0*b0, b0*b1, ...]
    vblendpd    $1, %ymm2, %ymm4, %ymm4  # us[0..3]
    vmulsd      %xmm2, %xmm6, %xmm6      # us[4] = b0 * b4

    # ---------------------------------------------------------------
    # u[4] = c1*u0[4] + c2*us[4] + c3*(-r*(fr[4]-fl[4]))
    # ---------------------------------------------------------------
    vmovsd      32(%rcx), %xmm0          # fl[4]
    vmovsd      72(%rcx), %xmm1          # fr[4]  (face i+1 = 40 bytes later)
    vsubsd      %xmm0, %xmm1, %xmm0      # fr[4] - fl[4]
    vmulsd      %xmm8,  %xmm0, %xmm0     # r * (fr[4]-fl[4])
    vxorpd      .LCsign(%rip), %xmm0, %xmm0   # negate
    vmulsd      %xmm11, %xmm0, %xmm0     # c3 * (...)
    vmulsd      %xmm9,  %xmm5, %xmm5     # c1 * u0[4]
    vmulsd      %xmm10, %xmm6, %xmm6     # c2 * us[4]
    vaddsd      %xmm6,  %xmm5, %xmm5     # c1*u0[4] + c2*us[4]
    vaddsd      %xmm0,  %xmm5, %xmm5     # u[4]

    # ---------------------------------------------------------------
    # u[0..3] = c1*u0 + c2*us + c3*(-r*(fr-fl))
    # ---------------------------------------------------------------
    vmovupd     0(%rcx),  %ymm0          # fl[0..3]
    vmovupd     40(%rcx), %ymm1          # fr[0..3]
    vsubpd      %ymm0, %ymm1, %ymm0      # fr - fl
    vmulpd      %ymm8,  %ymm0, %ymm0     # r*(fr-fl)
    vxorpd      .LCsign(%rip), %ymm0, %ymm0   # negate
    vmulpd      %ymm11, %ymm0, %ymm0     # c3 * (...)

    vmulpd      %ymm9,  %ymm3, %ymm3     # c1 * u0
    vmulpd      %ymm10, %ymm4, %ymm4     # c2 * us
    vaddpd      %ymm4, %ymm3, %ymm3      # c1*u0 + c2*us
    vaddpd      %ymm0, %ymm3, %ymm3      # u[0..3]

    # ---------------------------------------------------------------
    # rho = max(u[0], smalldens);  v = u/rho ;  e = max(u[4]/rho, smalle)
    # ---------------------------------------------------------------
    vmaxsd      %xmm12, %xmm3, %xmm14    # rho = (u0 > smalldens) ? u0 : smalldens
    vbroadcastsd %xmm14, %ymm15          # rho (broadcast)
    vdivpd      %ymm15, %ymm3, %ymm3     # [u0/rho, vx, vy, vz]
    vdivsd      %xmm14, %xmm5, %xmm5     # e = u[4]/rho
    vmaxsd      %xmm13, %xmm5, %xmm5     # e = (e > smalle) ? e : smalle

    # ---------------------------------------------------------------
    # ei = e - 0.5*(vx*vx + vy*vy + vz*vz);  ei = max(smalle, ei)
    # ---------------------------------------------------------------
    vpermpd     $0x39, %ymm3, %ymm6      # ymm6 = [vx, vy, vz, ...]
    vmulpd      %ymm6, %ymm6, %ymm7      #      = [vx2, vy2, vz2, ...]
    vhaddpd     %xmm7, %xmm7, %xmm0      # xmm0[0] = vx2 + vy2
    vextractf128 $1, %ymm7, %xmm1        # xmm1[0] = vz2
    vaddsd      %xmm1, %xmm0, %xmm0      # sum = vx2+vy2+vz2
    vmulsd      .LChalf(%rip), %xmm0, %xmm0
    vsubsd      %xmm0, %xmm5, %xmm14     # ei = e - 0.5*sum
    vmaxsd      %xmm13, %xmm14, %xmm14   # ei = (smalle > ei) ? smalle : ei

    # ---------------------------------------------------------------
    # store updated cell: rho, vx, vy, vz, e, ei
    # ---------------------------------------------------------------
    vmovsd      %xmm15, 0(%rdx)          # b[DENS] = rho
    vmovupd     %ymm6, 8(%rdx)           # b[VELX..VELZ] (+ scratch at ENER)
    vmovsd      %xmm5,  32(%rdx)         # b[ENER] = e
    vmovsd      %xmm14, 40(%rdx)         # b[EINT] = ei

    # ---------------------------------------------------------------
    addq    $48, %rsi                    # next s0 cell
    addq    $48, %rdx                    # next s cell
    addq    $40, %rcx                    # next left face
    decq    %rdi
    jg      .Lloop

.Ldone:
    ret

    .size spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 32
.LCsign:
    .quad 0x8000000000000000
    .quad 0x8000000000000000
    .quad 0x8000000000000000
    .quad 0x8000000000000000
.LChalf:
    .double 0.5

    .section .note.GNU-stack, "", @progbits
