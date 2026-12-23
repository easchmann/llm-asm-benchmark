    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function
spark_rkupdate:
    # Arguments:
    #   rdi = n, rsi = s0, rdx = s, rcx = flux
    #   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3
    #   xmm5 = smalldens, xmm6 = smalle

    divsd   %xmm1, %xmm0              # xmm0 = r = dt / dx
    movsd   .Lnegzero(%rip), %xmm1    # sign mask for unary negation
    movsd   .Lhalf(%rip), %xmm7       # 0.5
    movq    %rcx, %r8                 # current left-face flux

    # Register use inside the loop:
    #   xmm8-xmm12 = u[0]-u[4], then rho/vx/vy/vz/e temporaries
    #   xmm13 = old s0 density, later final total energy
    #   xmm14 = old s density, later scratch
    #   xmm15 = scratch

.Lcell_loop:
    movsd   0(%rsi), %xmm13           # a[DENS]
    movsd   0(%rdx), %xmm14           # b[DENS]

    # u[0] = c1*a[DENS] + c2*b[DENS]
    #        + c3 * -(r * (fr[0] - fl[0]))
    movapd  %xmm13, %xmm8
    mulsd   %xmm2, %xmm8
    movapd  %xmm14, %xmm15
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm8
    movsd   40(%r8), %xmm15
    subsd   0(%r8), %xmm15
    mulsd   %xmm0, %xmm15
    xorpd   %xmm1, %xmm15
    mulsd   %xmm4, %xmm15
    addsd   %xmm15, %xmm8

    # u[1]: x-momentum
    movapd  %xmm13, %xmm9
    mulsd   8(%rsi), %xmm9
    mulsd   %xmm2, %xmm9
    movapd  %xmm14, %xmm15
    mulsd   8(%rdx), %xmm15
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm9
    movsd   48(%r8), %xmm15
    subsd   8(%r8), %xmm15
    mulsd   %xmm0, %xmm15
    xorpd   %xmm1, %xmm15
    mulsd   %xmm4, %xmm15
    addsd   %xmm15, %xmm9

    # u[2]: y-momentum
    movapd  %xmm13, %xmm10
    mulsd   16(%rsi), %xmm10
    mulsd   %xmm2, %xmm10
    movapd  %xmm14, %xmm15
    mulsd   16(%rdx), %xmm15
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm10
    movsd   56(%r8), %xmm15
    subsd   16(%r8), %xmm15
    mulsd   %xmm0, %xmm15
    xorpd   %xmm1, %xmm15
    mulsd   %xmm4, %xmm15
    addsd   %xmm15, %xmm10

    # u[3]: z-momentum
    movapd  %xmm13, %xmm11
    mulsd   24(%rsi), %xmm11
    mulsd   %xmm2, %xmm11
    movapd  %xmm14, %xmm15
    mulsd   24(%rdx), %xmm15
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm11
    movsd   64(%r8), %xmm15
    subsd   24(%r8), %xmm15
    mulsd   %xmm0, %xmm15
    xorpd   %xmm1, %xmm15
    mulsd   %xmm4, %xmm15
    addsd   %xmm15, %xmm11

    # u[4]: total energy density
    movapd  %xmm13, %xmm12
    mulsd   32(%rsi), %xmm12
    mulsd   %xmm2, %xmm12
    movapd  %xmm14, %xmm15
    mulsd   32(%rdx), %xmm15
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm12
    movsd   72(%r8), %xmm15
    subsd   32(%r8), %xmm15
    mulsd   %xmm0, %xmm15
    xorpd   %xmm1, %xmm15
    mulsd   %xmm4, %xmm15
    addsd   %xmm15, %xmm12

    # rho = u[0] > smalldens ? u[0] : smalldens
    maxsd   %xmm5, %xmm8

    # Velocities and total energy per unit mass.
    divsd   %xmm8, %xmm9
    divsd   %xmm8, %xmm10
    divsd   %xmm8, %xmm11
    divsd   %xmm8, %xmm12

    # e = smalle > e ? smalle : e
    # Reversed maxsd operands also preserve the C behavior for a NaN e.
    movapd  %xmm6, %xmm13
    maxsd   %xmm12, %xmm13            # xmm13 = clamped e

    # ei = e - 0.5 * (vx*vx + vy*vy + vz*vz)
    movapd  %xmm9, %xmm14
    mulsd   %xmm9, %xmm14
    movapd  %xmm10, %xmm15
    mulsd   %xmm10, %xmm15
    addsd   %xmm15, %xmm14
    movapd  %xmm11, %xmm15
    mulsd   %xmm11, %xmm15
    addsd   %xmm15, %xmm14
    mulsd   %xmm7, %xmm14

    movapd  %xmm13, %xmm12
    subsd   %xmm14, %xmm12            # xmm12 = ei

    # b[EINT] = smalle > ei ? smalle : ei
    movapd  %xmm6, %xmm14
    maxsd   %xmm12, %xmm14

    movsd   %xmm8, 0(%rdx)
    movsd   %xmm9, 8(%rdx)
    movsd   %xmm10, 16(%rdx)
    movsd   %xmm11, 24(%rdx)
    movsd   %xmm13, 32(%rdx)
    movsd   %xmm14, 40(%rdx)

    addq    $48, %rsi                 # next s0 cell
    addq    $48, %rdx                 # next s cell
    addq    $40, %r8                  # next pair of flux faces
    decq    %rdi
    jne     .Lcell_loop

    ret
    .size spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .p2align 3
.Lhalf:
    .quad   0x3fe0000000000000        # 0.5
.Lnegzero:
    .quad   0x8000000000000000        # -0.0 / scalar sign-bit mask

    .section .note.GNU-stack,"",@progbits
