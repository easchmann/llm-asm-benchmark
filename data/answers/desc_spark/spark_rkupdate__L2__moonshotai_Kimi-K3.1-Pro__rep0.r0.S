    .text
    .p2align 4
    .globl spark_rkupdate
    .type spark_rkupdate, @function
spark_rkupdate:
    /*
     * Arguments:
     *   rdi   = n
     *   rsi   = s0
     *   rdx   = s
     *   rcx   = flux
     *   xmm0  = dt
     *   xmm1  = dx
     *   xmm2  = c1
     *   xmm3  = c2
     *   xmm4  = c3
     *   xmm5  = smalldens
     *   xmm6  = smalle
     *
     * Replace theta * ((F+ - F-) / dx) by
     * (theta / dx) * (F+ - F-).  xmm0 holds theta / dx.
     */
    mulsd   %xmm4, %xmm0
    divsd   %xmm1, %xmm0

.Lcell_loop:
    /* xmm7 = c1 * rho0, xmm8 = c2 * rhos. */
    movsd   0(%rsi), %xmm7
    mulsd   %xmm2, %xmm7
    movsd   0(%rdx), %xmm8
    mulsd   %xmm3, %xmm8

    /* Density. */
    movapd  %xmm7, %xmm9
    addsd   %xmm8, %xmm9
    movsd   40(%rcx), %xmm14
    subsd   0(%rcx), %xmm14
    mulsd   %xmm0, %xmm14
    subsd   %xmm14, %xmm9

    /* X-momentum. */
    movsd   8(%rsi), %xmm10
    mulsd   %xmm7, %xmm10
    movsd   8(%rdx), %xmm14
    mulsd   %xmm8, %xmm14
    addsd   %xmm14, %xmm10
    movsd   48(%rcx), %xmm14
    subsd   8(%rcx), %xmm14
    mulsd   %xmm0, %xmm14
    subsd   %xmm14, %xmm10

    /* Y-momentum. */
    movsd   16(%rsi), %xmm11
    mulsd   %xmm7, %xmm11
    movsd   16(%rdx), %xmm14
    mulsd   %xmm8, %xmm14
    addsd   %xmm14, %xmm11
    movsd   56(%rcx), %xmm14
    subsd   16(%rcx), %xmm14
    mulsd   %xmm0, %xmm14
    subsd   %xmm14, %xmm11

    /* Z-momentum. */
    movsd   24(%rsi), %xmm12
    mulsd   %xmm7, %xmm12
    movsd   24(%rdx), %xmm14
    mulsd   %xmm8, %xmm14
    addsd   %xmm14, %xmm12
    movsd   64(%rcx), %xmm14
    subsd   24(%rcx), %xmm14
    mulsd   %xmm0, %xmm14
    subsd   %xmm14, %xmm12

    /* Total-energy conservative variable. */
    movsd   32(%rsi), %xmm13
    mulsd   %xmm7, %xmm13
    movsd   32(%rdx), %xmm14
    mulsd   %xmm8, %xmm14
    addsd   %xmm14, %xmm13
    movsd   72(%rcx), %xmm14
    subsd   32(%rcx), %xmm14
    mulsd   %xmm0, %xmm14
    subsd   %xmm14, %xmm13

    /* rho+ = max(rho~, smalldens). */
    maxsd   %xmm5, %xmm9
    movsd   %xmm9, 0(%rdx)

    /* Velocities and total energy per unit mass use clipped density. */
    divsd   %xmm9, %xmm10
    divsd   %xmm9, %xmm11
    divsd   %xmm9, %xmm12
    divsd   %xmm9, %xmm13

    movsd   %xmm10, 8(%rdx)
    movsd   %xmm11, 16(%rdx)
    movsd   %xmm12, 24(%rdx)

    /* q+ = max(smalle, E~ / rho+). */
    maxsd   %xmm6, %xmm13
    movsd   %xmm13, 32(%rdx)

    /* k+ = 0.5 * (vx^2 + vy^2 + vz^2). */
    movapd  %xmm10, %xmm14
    mulsd   %xmm10, %xmm14
    movapd  %xmm11, %xmm15
    mulsd   %xmm11, %xmm15
    addsd   %xmm15, %xmm14
    movapd  %xmm12, %xmm15
    mulsd   %xmm12, %xmm15
    addsd   %xmm15, %xmm14
    mulsd   .Lhalf(%rip), %xmm14

    /* e+ = max(smalle, q+ - k+). */
    subsd   %xmm14, %xmm13
    maxsd   %xmm6, %xmm13
    movsd   %xmm13, 40(%rdx)

    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jne     .Lcell_loop

    ret
    .size spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .p2align 3
.Lhalf:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
