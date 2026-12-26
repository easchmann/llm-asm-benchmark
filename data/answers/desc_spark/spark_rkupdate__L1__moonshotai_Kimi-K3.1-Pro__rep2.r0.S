    .text
    .p2align 4
    .globl spark_rkupdate
    .type spark_rkupdate, @function
spark_rkupdate:
    # Integer arguments:
    #   rdi = n, rsi = s0, rdx = s, rcx = flux
    # Floating-point arguments:
    #   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2,
    #   xmm4 = c3, xmm5 = smalldens, xmm6 = smalle

    testq   %rdi, %rdi
    jle     .Ldone

    # Keep dt/dx in xmm0 for the entire loop.
    divsd   %xmm1, %xmm0

    .p2align 4
.Lcell_loop:
    # xmm7 = rho0, xmm8 = rho
    movsd   0(%rsi), %xmm7
    movsd   0(%rdx), %xmm8

    # W[0] = c1*rho0 + c2*rho - c3*(dt/dx)*(fr[0]-fl[0])
    movapd  %xmm7, %xmm9
    mulsd   %xmm2, %xmm9
    movapd  %xmm8, %xmm1
    mulsd   %xmm3, %xmm1
    addsd   %xmm1, %xmm9
    movsd   40(%rcx), %xmm1
    subsd   0(%rcx), %xmm1
    mulsd   %xmm0, %xmm1
    mulsd   %xmm4, %xmm1
    subsd   %xmm1, %xmm9

    # xmm9 = rho' = max(W[0], smalldens)
    maxsd   %xmm5, %xmm9

    # W[1], followed by vx' = W[1]/rho'
    movsd   8(%rsi), %xmm10
    mulsd   %xmm7, %xmm10
    mulsd   %xmm2, %xmm10
    movsd   8(%rdx), %xmm1
    mulsd   %xmm8, %xmm1
    mulsd   %xmm3, %xmm1
    addsd   %xmm1, %xmm10
    movsd   48(%rcx), %xmm1
    subsd   8(%rcx), %xmm1
    mulsd   %xmm0, %xmm1
    mulsd   %xmm4, %xmm1
    subsd   %xmm1, %xmm10
    divsd   %xmm9, %xmm10

    # W[2], followed by vy' = W[2]/rho'
    movsd   16(%rsi), %xmm11
    mulsd   %xmm7, %xmm11
    mulsd   %xmm2, %xmm11
    movsd   16(%rdx), %xmm1
    mulsd   %xmm8, %xmm1
    mulsd   %xmm3, %xmm1
    addsd   %xmm1, %xmm11
    movsd   56(%rcx), %xmm1
    subsd   16(%rcx), %xmm1
    mulsd   %xmm0, %xmm1
    mulsd   %xmm4, %xmm1
    subsd   %xmm1, %xmm11
    divsd   %xmm9, %xmm11

    # W[3], followed by vz' = W[3]/rho'
    movsd   24(%rsi), %xmm12
    mulsd   %xmm7, %xmm12
    mulsd   %xmm2, %xmm12
    movsd   24(%rdx), %xmm1
    mulsd   %xmm8, %xmm1
    mulsd   %xmm3, %xmm1
    addsd   %xmm1, %xmm12
    movsd   64(%rcx), %xmm1
    subsd   24(%rcx), %xmm1
    mulsd   %xmm0, %xmm1
    mulsd   %xmm4, %xmm1
    subsd   %xmm1, %xmm12
    divsd   %xmm9, %xmm12

    # W[4], followed by E' = max(W[4]/rho', smalle)
    movsd   32(%rsi), %xmm13
    mulsd   %xmm7, %xmm13
    mulsd   %xmm2, %xmm13
    movsd   32(%rdx), %xmm1
    mulsd   %xmm8, %xmm1
    mulsd   %xmm3, %xmm1
    addsd   %xmm1, %xmm13
    movsd   72(%rcx), %xmm1
    subsd   32(%rcx), %xmm1
    mulsd   %xmm0, %xmm1
    mulsd   %xmm4, %xmm1
    subsd   %xmm1, %xmm13
    divsd   %xmm9, %xmm13
    maxsd   %xmm6, %xmm13

    # xmm1 = 0.5*(vx'^2 + vy'^2 + vz'^2)
    movapd  %xmm10, %xmm1
    mulsd   %xmm10, %xmm1
    movapd  %xmm11, %xmm14
    mulsd   %xmm11, %xmm14
    addsd   %xmm14, %xmm1
    movapd  %xmm12, %xmm14
    mulsd   %xmm12, %xmm14
    addsd   %xmm14, %xmm1
    mulsd   .Lhalf(%rip), %xmm1

    # xmm14 = e' = max(E' - kinetic_energy, smalle)
    movapd  %xmm13, %xmm14
    subsd   %xmm1, %xmm14
    maxsd   %xmm6, %xmm14

    # Store all six output values.  The old internal energy was never read.
    movsd   %xmm9,  0(%rdx)
    movsd   %xmm10, 8(%rdx)
    movsd   %xmm11, 16(%rdx)
    movsd   %xmm12, 24(%rdx)
    movsd   %xmm13, 32(%rdx)
    movsd   %xmm14, 40(%rdx)

    # Advance by one cell and one flux face.
    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jne     .Lcell_loop

.Ldone:
    ret
    .size spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .p2align 3
.Lhalf:
    .quad   0x3fe0000000000000    # 0.5

    .section .note.GNU-stack,"",@progbits
