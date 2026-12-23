.text
.globl spark_rkupdate
.type spark_rkupdate,@function

# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                      double dt, double dx, double c1, double c2, double c3,
#                      double smalldens, double smalle)
#
# Integer args: n -> rdi, s0 -> rsi, s -> rdx, flux -> rcx
# FP args: dt -> xmm0, dx -> xmm1, c1 -> xmm2, c2 -> xmm3, c3 -> xmm4,
#          smalldens -> xmm5, smalle -> xmm6

spark_rkupdate:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %r12
    pushq   %r13
    pushq   %r14

    # compute scale = c3 * dt / dx  (c3*dt/dx) -> keep in xmm7
    mulsd   %xmm0, %xmm4     # xmm4 = c3*dt
    divsd   %xmm1, %xmm4     # xmm4 = c3*dt/dx
    movsd   %xmm4, %xmm7     # xmm7 = scale

    # broadcast c1, c2, scale, smalldens, smalle into xmm registers we keep
    # xmm2 = c1, xmm3 = c2, xmm7 = scale, xmm5 = smalldens, xmm6 = smalle

    xorq    %r8, %r8        # i = 0

.Lloop:
    # pointers for cell i
    # s0_cell = s0 + 6*i*8 = rsi + 48*i
    movq    %r8, %r9
    imulq   $48, %r9
    leaq    (%rsi, %r9), %r10   # s0_cell
    leaq    (%rdx, %r9), %r11   # s_cell

    # flux pointers: flux + 5*i*8 = rcx + 40*i  (left face), right face = +40
    movq    %r8, %r12
    imulq   $40, %r12
    leaq    (%rcx, %r12), %r13   # left flux
    leaq    40(%r13), %r14       # right flux

    # Load s0 values: density, vx,vy,vz, etot  (5 doubles at offsets 0,8,16,24,32)
    movsd   0(%r10), %xmm8    # s0 dens
    movsd   8(%r10), %xmm9    # s0 vx
    movsd   16(%r10), %xmm10  # s0 vy
    movsd   24(%r10), %xmm11  # s0 vz
    movsd   32(%r10), %xmm12  # s0 etot

    # Load s values
    movsd   0(%r11), %xmm13   # s dens
    movsd   8(%r11), %xmm14   # s vx
    movsd   16(%r11), %xmm15  # s vy
    movsd   24(%r11), %xmm0   # s vz  (xmm0 free now, dt not needed anymore per-iter except reused via xmm7)
    movsd   32(%r11), %xmm1   # s etot (xmm1 free, dx not needed anymore)

    # conserved s0: dens, dens*vx, dens*vy, dens*vz, dens*etot
    mulsd   %xmm8, %xmm9    # xmm9 = s0 dens*vx
    mulsd   %xmm8, %xmm10   # xmm10 = s0 dens*vy
    mulsd   %xmm8, %xmm11   # xmm11 = s0 dens*vz
    mulsd   %xmm8, %xmm12   # xmm12 = s0 dens*etot
    # xmm8 = s0 dens (mass conserved)

    # conserved s: dens, dens*vx, dens*vy, dens*vz, dens*etot
    mulsd   %xmm13, %xmm14  # xmm14 = s dens*vx
    mulsd   %xmm13, %xmm15  # xmm15 = s dens*vy
    mulsd   %xmm13, %xmm0   # xmm0 = s dens*vz
    mulsd   %xmm13, %xmm1   # xmm1 = s dens*etot
    # xmm13 = s dens (mass conserved)

    # combine: c1*s0 + c2*s  -> store into xmm8..xmm12 (reuse)
    mulsd   %xmm2, %xmm8
    mulsd   %xmm3, %xmm13
    addsd   %xmm13, %xmm8     # xmm8 = combined mass

    mulsd   %xmm2, %xmm9
    mulsd   %xmm3, %xmm14
    addsd   %xmm14, %xmm9     # xmm9 = combined momx

    mulsd   %xmm2, %xmm10
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm10    # xmm10 = combined momy

    mulsd   %xmm2, %xmm11
    mulsd   %xmm3, %xmm0
    addsd   %xmm0, %xmm11     # xmm11 = combined momz

    mulsd   %xmm2, %xmm12
    mulsd   %xmm3, %xmm1
    addsd   %xmm1, %xmm12     # xmm12 = combined energy

    # load flux diffs: right - left, for mass, momx, momy, momz, energy
    movsd   0(%r14), %xmm0
    subsd   0(%r13), %xmm0    # dmass
    movsd   8(%r14), %xmm1
    subsd   8(%r13), %xmm1    # dmomx
    movsd   16(%r14), %xmm13
    subsd   16(%r13), %xmm13  # dmomy
    movsd   24(%r14), %xmm14
    subsd   24(%r13), %xmm14  # dmomz
    movsd   32(%r14), %xmm15
    subsd   32(%r13), %xmm15  # denergy

    # multiply each diff by scale (xmm7) and subtract from combined
    mulsd   %xmm7, %xmm0
    subsd   %xmm0, %xmm8     # mass final

    mulsd   %xmm7, %xmm1
    subsd   %xmm1, %xmm9     # momx final

    mulsd   %xmm7, %xmm13
    subsd   %xmm13, %xmm10   # momy final

    mulsd   %xmm7, %xmm14
    subsd   %xmm14, %xmm11   # momz final

    mulsd   %xmm7, %xmm15
    subsd   %xmm15, %xmm12   # energy final

    # new density = max(mass, smalldens)
    maxsd   %xmm5, %xmm8     # xmm8 = new dens

    # new velocities = momentum / new dens
    movsd   %xmm8, %xmm1
    movsd   %xmm9, %xmm0
    divsd   %xmm1, %xmm0      # vx
    movsd   %xmm0, %xmm9

    movsd   %xmm8, %xmm1
    movsd   %xmm10, %xmm0
    divsd   %xmm1, %xmm0      # vy
    movsd   %xmm0, %xmm10

    movsd   %xmm8, %xmm1
    movsd   %xmm11, %xmm0
    divsd   %xmm1, %xmm0      # vz
    movsd   %xmm0, %xmm11

    # new total energy per mass = max(energy/newdens, smalle)
    movsd   %xmm8, %xmm1
    movsd   %xmm12, %xmm0
    divsd   %xmm1, %xmm0
    maxsd   %xmm6, %xmm0
    movsd   %xmm0, %xmm12     # etot new

    # internal energy = etot - 0.5*(vx^2+vy^2+vz^2), at least smalle
    movsd   %xmm9, %xmm0
    mulsd   %xmm9, %xmm0      # vx^2
    movsd   %xmm10, %xmm1
    mulsd   %xmm10, %xmm1     # vy^2
    addsd   %xmm1, %xmm0
    movsd   %xmm11, %xmm1
    mulsd   %xmm11, %xmm1     # vz^2
    addsd   %xmm1, %xmm0      # sum sq

    movsd   .Lhalf(%rip), %xmm1
    mulsd   %xmm1, %xmm0      # 0.5 * sumsq

    movsd   %xmm12, %xmm1
    subsd   %xmm0, %xmm1      # eint
    maxsd   %xmm6, %xmm1      # eint final

    # store results
    movsd   %xmm8, 0(%r11)
    movsd   %xmm9, 8(%r11)
    movsd   %xmm10, 16(%r11)
    movsd   %xmm11, 24(%r11)
    movsd   %xmm12, 32(%r11)
    movsd   %xmm1, 40(%r11)

    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lloop

    popq    %r14
    popq    %r13
    popq    %r12

.Ldone:
    ret

.section .rodata
.align 8
.Lhalf:
    .quad 0x3FE0000000000000   # 0.5
