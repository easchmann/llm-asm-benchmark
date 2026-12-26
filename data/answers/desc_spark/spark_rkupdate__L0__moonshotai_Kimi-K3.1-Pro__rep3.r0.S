    .section .rodata
    .p2align 3
.L_half:
    .double 0.5

    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function
spark_rkupdate:
    # xmm0 = dt/dx; xmm1 = 0.5
    divsd   %xmm1, %xmm0
    movsd   .L_half(%rip), %xmm1

    # xmm15 = mask containing -0.0 in each 64-bit lane
    pcmpeqd %xmm15, %xmm15
    psllq   $63, %xmm15

.L_cell_loop:
    # u[0] = c1*s0 density + c2*s density - c3*r*flux difference
    movsd   (%rsi), %xmm7
    mulsd   %xmm2, %xmm7
    movsd   (%rdx), %xmm12
    mulsd   %xmm3, %xmm12
    addsd   %xmm12, %xmm7
    movsd   40(%rcx), %xmm12
    subsd   (%rcx), %xmm12
    mulsd   %xmm0, %xmm12
    xorpd   %xmm15, %xmm12
    mulsd   %xmm4, %xmm12
    addsd   %xmm12, %xmm7

    # u[1]: x-momentum
    movsd   (%rsi), %xmm8
    mulsd   8(%rsi), %xmm8
    mulsd   %xmm2, %xmm8
    movsd   (%rdx), %xmm12
    mulsd   8(%rdx), %xmm12
    mulsd   %xmm3, %xmm12
    addsd   %xmm12, %xmm8
    movsd   48(%rcx), %xmm12
    subsd   8(%rcx), %xmm12
    mulsd   %xmm0, %xmm12
    xorpd   %xmm15, %xmm12
    mulsd   %xmm4, %xmm12
    addsd   %xmm12, %xmm8

    # u[2]: y-momentum
    movsd   (%rsi), %xmm9
    mulsd   16(%rsi), %xmm9
    mulsd   %xmm2, %xmm9
    movsd   (%rdx), %xmm12
    mulsd   16(%rdx), %xmm12
    mulsd   %xmm3, %xmm12
    addsd   %xmm12, %xmm9
    movsd   56(%rcx), %xmm12
    subsd   16(%rcx), %xmm12
    mulsd   %xmm0, %xmm12
    xorpd   %xmm15, %xmm12
    mulsd   %xmm4, %xmm12
    addsd   %xmm12, %xmm9

    # u[3]: z-momentum
    movsd   (%rsi), %xmm10
    mulsd   24(%rsi), %xmm10
    mulsd   %xmm2, %xmm10
    movsd   (%rdx), %xmm12
    mulsd   24(%rdx), %xmm12
    mulsd   %xmm3, %xmm12
    addsd   %xmm12, %xmm10
    movsd   64(%rcx), %xmm12
    subsd   24(%rcx), %xmm12
    mulsd   %xmm0, %xmm12
    xorpd   %xmm15, %xmm12
    mulsd   %xmm4, %xmm12
    addsd   %xmm12, %xmm10

    # u[4]: total energy density
    movsd   (%rsi), %xmm11
    mulsd   32(%rsi), %xmm11
    mulsd   %xmm2, %xmm11
    movsd   (%rdx), %xmm12
    mulsd   32(%rdx), %xmm12
    mulsd   %xmm3, %xmm12
    addsd   %xmm12, %xmm11
    movsd   72(%rcx), %xmm12
    subsd   32(%rcx), %xmm12
    mulsd   %xmm0, %xmm12
    xorpd   %xmm15, %xmm12
    mulsd   %xmm4, %xmm12
    addsd   %xmm12, %xmm11

    # rho = u[0] > smalldens ? u[0] : smalldens
    maxsd   %xmm5, %xmm7

    # Velocities and total energy per unit mass
    divsd   %xmm7, %xmm8
    divsd   %xmm7, %xmm9
    divsd   %xmm7, %xmm10
    divsd   %xmm7, %xmm11

    # e = smalle > e ? smalle : e
    movsd   %xmm6, %xmm12
    maxsd   %xmm11, %xmm12
    movsd   %xmm12, %xmm11

    # 0.5 * (vx*vx + vy*vy + vz*vz)
    movsd   %xmm8, %xmm12
    mulsd   %xmm8, %xmm12
    movsd   %xmm9, %xmm13
    mulsd   %xmm9, %xmm13
    addsd   %xmm13, %xmm12
    movsd   %xmm10, %xmm13
    mulsd   %xmm10, %xmm13
    addsd   %xmm13, %xmm12
    mulsd   %xmm1, %xmm12

    # ei = e - kinetic energy
    movsd   %xmm11, %xmm13
    subsd   %xmm12, %xmm13

    # internal energy = smalle > ei ? smalle : ei
    movsd   %xmm6, %xmm12
    maxsd   %xmm13, %xmm12

    # Store all six state values
    movsd   %xmm7,  (%rdx)
    movsd   %xmm8,  8(%rdx)
    movsd   %xmm9,  16(%rdx)
    movsd   %xmm10, 24(%rdx)
    movsd   %xmm11, 32(%rdx)
    movsd   %xmm12, 40(%rdx)

    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jne     .L_cell_loop

    ret
    .size spark_rkupdate, .-spark_rkupdate

    .section .note.GNU-stack,"",@progbits
