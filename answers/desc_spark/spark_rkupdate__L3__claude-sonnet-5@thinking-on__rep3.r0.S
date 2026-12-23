# spark_rkupdate - x86-64 SysV AT&T GNU assembler implementation
#
# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                      double dt, double dx, double c1, double c2, double c3,
#                      double smalldens, double smalle)
#
# Integer args: rdi=n, rsi=s0, rdx=s, rcx=flux
# FP args:      xmm0=dt, xmm1=dx, xmm2=c1, xmm3=c2, xmm4=c3,
#               xmm5=smalldens, xmm6=smalle

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5

    .section .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function
spark_rkupdate:
    # scale = c3 * dt / dx   -> keep in xmm0
    divsd   %xmm1, %xmm0
    mulsd   %xmm4, %xmm0

    movsd   .Lhalf(%rip), %xmm13

    movq    %rsi, %r9        # r9  -> s0 cell pointer
    movq    %rdx, %r10       # r10 -> s  cell pointer (read & write)
    movq    %rcx, %r11       # r11 -> flux left-face pointer (face i)

.Lloop:
    # ---- mass component ----
    movsd   (%r9), %xmm1          # d0
    mulsd   %xmm2, %xmm1          # c1*d0
    movsd   (%r10), %xmm7         # ds
    mulsd   %xmm3, %xmm7          # c2*ds
    addsd   %xmm7, %xmm1          # c1*d0 + c2*ds
    movsd   40(%r11), %xmm7       # faceR mass
    subsd   (%r11), %xmm7         # faceR - faceL
    mulsd   %xmm0, %xmm7          # scale * fd_mass
    subsd   %xmm7, %xmm1          # combined_mass

    # ---- x-momentum component ----
    movsd   (%r9), %xmm9
    mulsd   8(%r9), %xmm9         # d0*vx0
    mulsd   %xmm2, %xmm9
    movsd   (%r10), %xmm8
    mulsd   8(%r10), %xmm8        # ds*vxs
    mulsd   %xmm3, %xmm8
    addsd   %xmm8, %xmm9
    movsd   48(%r11), %xmm8
    subsd   8(%r11), %xmm8
    mulsd   %xmm0, %xmm8
    subsd   %xmm8, %xmm9          # combined_momx

    # ---- y-momentum component ----
    movsd   (%r9), %xmm10
    mulsd   16(%r9), %xmm10
    mulsd   %xmm2, %xmm10
    movsd   (%r10), %xmm8
    mulsd   16(%r10), %xmm8
    mulsd   %xmm3, %xmm8
    addsd   %xmm8, %xmm10
    movsd   56(%r11), %xmm8
    subsd   16(%r11), %xmm8
    mulsd   %xmm0, %xmm8
    subsd   %xmm8, %xmm10         # combined_momy

    # ---- z-momentum component ----
    movsd   (%r9), %xmm11
    mulsd   24(%r9), %xmm11
    mulsd   %xmm2, %xmm11
    movsd   (%r10), %xmm8
    mulsd   24(%r10), %xmm8
    mulsd   %xmm3, %xmm8
    addsd   %xmm8, %xmm11
    movsd   64(%r11), %xmm8
    subsd   24(%r11), %xmm8
    mulsd   %xmm0, %xmm8
    subsd   %xmm8, %xmm11         # combined_momz

    # ---- energy component ----
    movsd   (%r9), %xmm12
    mulsd   32(%r9), %xmm12       # d0*e0
    mulsd   %xmm2, %xmm12
    movsd   (%r10), %xmm8
    mulsd   32(%r10), %xmm8       # ds*es
    mulsd   %xmm3, %xmm8
    addsd   %xmm8, %xmm12
    movsd   72(%r11), %xmm8
    subsd   32(%r11), %xmm8
    mulsd   %xmm0, %xmm8
    subsd   %xmm8, %xmm12         # combined_energy

    # newdens = max(combined_mass, smalldens)
    maxsd   %xmm5, %xmm1

    # velocities = momentum / newdens
    divsd   %xmm1, %xmm9          # newvel_x
    divsd   %xmm1, %xmm10         # newvel_y
    divsd   %xmm1, %xmm11         # newvel_z

    # newtotE = max(energy/newdens, smalle)
    divsd   %xmm1, %xmm12
    maxsd   %xmm6, %xmm12

    # ke2 = vx^2 + vy^2 + vz^2
    movsd   %xmm9, %xmm14
    mulsd   %xmm9, %xmm14
    movsd   %xmm10, %xmm15
    mulsd   %xmm10, %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm11, %xmm15
    mulsd   %xmm11, %xmm15
    addsd   %xmm15, %xmm14
    mulsd   %xmm13, %xmm14        # 0.5 * ke2

    # newinternalE = max(newtotE - 0.5*ke2, smalle)
    movsd   %xmm12, %xmm15
    subsd   %xmm14, %xmm15
    maxsd   %xmm6, %xmm15

    # store results into s[i]
    movsd   %xmm1, (%r10)
    movsd   %xmm9, 8(%r10)
    movsd   %xmm10, 16(%r10)
    movsd   %xmm11, 24(%r10)
    movsd   %xmm12, 32(%r10)
    movsd   %xmm15, 40(%r10)

    addq    $48, %r9
    addq    $48, %r10
    addq    $40, %r11
    decq    %rdi
    jnz     .Lloop

    ret
    .size spark_rkupdate, .-spark_rkupdate
