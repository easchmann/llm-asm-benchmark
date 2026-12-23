    .text
    .p2align 4
    .globl spark_rkupdate
    .type spark_rkupdate, @function
spark_rkupdate:
    # xmm0 = -(dt/dx), xmm1 = 0.5
    # xmm2 = c1, xmm3 = c2, xmm4 = c3
    # xmm5 = smalldens, xmm6 = smalle
    divsd   %xmm1, %xmm0
    xorpd   .Lsign_mask(%rip), %xmm0
    movsd   .Lhalf(%rip), %xmm1

.Lcell_loop:
    # Preserve the original density of s[i] until all state values
    # have been read and all five W components have been formed.
    movsd   (%rdx), %xmm15

    # W[0] = c1*rho0 + c2*rho
    #        + c3*(-(dt/dx)*(flux[i+1][0] - flux[i][0]))
    movsd   (%rsi), %xmm10
    mulsd   %xmm2, %xmm10
    movsd   %xmm15, %xmm7
    mulsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm10
    movsd   40(%rcx), %xmm7
    subsd   (%rcx), %xmm7
    mulsd   %xmm0, %xmm7
    mulsd   %xmm4, %xmm7
    addsd   %xmm7, %xmm10

    # W[1], x-momentum
    movsd   8(%rsi), %xmm11
    mulsd   (%rsi), %xmm11
    mulsd   %xmm2, %xmm11
    movsd   8(%rdx), %xmm7
    mulsd   %xmm15, %xmm7
    mulsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm11
    movsd   48(%rcx), %xmm7
    subsd   8(%rcx), %xmm7
    mulsd   %xmm0, %xmm7
    mulsd   %xmm4, %xmm7
    addsd   %xmm7, %xmm11

    # W[2], y-momentum
    movsd   16(%rsi), %xmm12
    mulsd   (%rsi), %xmm12
    mulsd   %xmm2, %xmm12
    movsd   16(%rdx), %xmm7
    mulsd   %xmm15, %xmm7
    mulsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm12
    movsd   56(%rcx), %xmm7
    subsd   16(%rcx), %xmm7
    mulsd   %xmm0, %xmm7
    mulsd   %xmm4, %xmm7
    addsd   %xmm7, %xmm12

    # W[3], z-momentum
    movsd   24(%rsi), %xmm13
    mulsd   (%rsi), %xmm13
    mulsd   %xmm2, %xmm13
    movsd   24(%rdx), %xmm7
    mulsd   %xmm15, %xmm7
    mulsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm13
    movsd   64(%rcx), %xmm7
    subsd   24(%rcx), %xmm7
    mulsd   %xmm0, %xmm7
    mulsd   %xmm4, %xmm7
    addsd   %xmm7, %xmm13

    # W[4], total energy per unit volume
    movsd   32(%rsi), %xmm14
    mulsd   (%rsi), %xmm14
    mulsd   %xmm2, %xmm14
    movsd   32(%rdx), %xmm7
    mulsd   %xmm15, %xmm7
    mulsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm14
    movsd   72(%rcx), %xmm7
    subsd   32(%rcx), %xmm7
    mulsd   %xmm0, %xmm7
    mulsd   %xmm4, %xmm7
    addsd   %xmm7, %xmm14

    # rho' and the three updated velocities
    maxsd   %xmm5, %xmm10
    movsd   %xmm10, (%rdx)

    divsd   %xmm10, %xmm11
    movsd   %xmm11, 8(%rdx)
    divsd   %xmm10, %xmm12
    movsd   %xmm12, 16(%rdx)
    divsd   %xmm10, %xmm13
    movsd   %xmm13, 24(%rdx)

    # E' = max(W[4]/rho', smalle)
    divsd   %xmm10, %xmm14
    maxsd   %xmm6, %xmm14
    movsd   %xmm14, 32(%rdx)

    # e' = max(E' - 0.5*(vx'^2 + vy'^2 + vz'^2), smalle)
    movsd   %xmm11, %xmm7
    mulsd   %xmm7, %xmm7
    movsd   %xmm12, %xmm8
    mulsd   %xmm8, %xmm8
    addsd   %xmm8, %xmm7
    movsd   %xmm13, %xmm8
    mulsd   %xmm8, %xmm8
    addsd   %xmm8, %xmm7
    mulsd   %xmm1, %xmm7

    movsd   %xmm14, %xmm8
    subsd   %xmm7, %xmm8
    maxsd   %xmm6, %xmm8
    movsd   %xmm8, 40(%rdx)

    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jne     .Lcell_loop

    ret
    .size spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .p2align 4
.Lsign_mask:
    .quad   0x8000000000000000
    .quad   0
.Lhalf:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
