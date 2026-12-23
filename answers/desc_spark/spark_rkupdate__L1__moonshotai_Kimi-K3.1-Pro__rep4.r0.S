    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function
spark_rkupdate:
    # Precompute -(dt/dx).  The other incoming registers hold:
    #   xmm2 = c1, xmm3 = c2, xmm4 = c3
    #   xmm5 = smalldens, xmm6 = smalle
    divsd   %xmm1, %xmm0
    xorpd   .Lsign_mask(%rip), %xmm0

    testq   %rdi, %rdi
    jle     .Ldone

.Lcell_loop:
    # xmm7 = rho0, xmm8 = rho
    movsd   0(%rsi), %xmm7
    movsd   0(%rdx), %xmm8

    # W[0], followed by rho' = max(W[0], smalldens).
    movsd   %xmm7, %xmm9
    mulsd   %xmm2, %xmm9
    movsd   %xmm8, %xmm15
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm9
    movsd   40(%rcx), %xmm15
    subsd   0(%rcx), %xmm15
    mulsd   %xmm0, %xmm15
    mulsd   %xmm4, %xmm15
    addsd   %xmm15, %xmm9
    maxsd   %xmm5, %xmm9

    # vx' = W[1] / rho'
    movsd   8(%rsi), %xmm10
    mulsd   %xmm7, %xmm10
    mulsd   %xmm2, %xmm10
    movsd   8(%rdx), %xmm14
    mulsd   %xmm8, %xmm14
    mulsd   %xmm3, %xmm14
    addsd   %xmm14, %xmm10
    movsd   48(%rcx), %xmm14
    subsd   8(%rcx), %xmm14
    mulsd   %xmm0, %xmm14
    mulsd   %xmm4, %xmm14
    addsd   %xmm14, %xmm10
    divsd   %xmm9, %xmm10

    # vy' = W[2] / rho'
    movsd   16(%rsi), %xmm11
    mulsd   %xmm7, %xmm11
    mulsd   %xmm2, %xmm11
    movsd   16(%rdx), %xmm14
    mulsd   %xmm8, %xmm14
    mulsd   %xmm3, %xmm14
    addsd   %xmm14, %xmm11
    movsd   56(%rcx), %xmm14
    subsd   16(%rcx), %xmm14
    mulsd   %xmm0, %xmm14
    mulsd   %xmm4, %xmm14
    addsd   %xmm14, %xmm11
    divsd   %xmm9, %xmm11

    # vz' = W[3] / rho'
    movsd   24(%rsi), %xmm12
    mulsd   %xmm7, %xmm12
    mulsd   %xmm2, %xmm12
    movsd   24(%rdx), %xmm14
    mulsd   %xmm8, %xmm14
    mulsd   %xmm3, %xmm14
    addsd   %xmm14, %xmm12
    movsd   64(%rcx), %xmm14
    subsd   24(%rcx), %xmm14
    mulsd   %xmm0, %xmm14
    mulsd   %xmm4, %xmm14
    addsd   %xmm14, %xmm12
    divsd   %xmm9, %xmm12

    # E' = max(W[4] / rho', smalle)
    movsd   32(%rsi), %xmm13
    mulsd   %xmm7, %xmm13
    mulsd   %xmm2, %xmm13
    movsd   32(%rdx), %xmm14
    mulsd   %xmm8, %xmm14
    mulsd   %xmm3, %xmm14
    addsd   %xmm14, %xmm13
    movsd   72(%rcx), %xmm14
    subsd   32(%rcx), %xmm14
    mulsd   %xmm0, %xmm14
    mulsd   %xmm4, %xmm14
    addsd   %xmm14, %xmm13
    divsd   %xmm9, %xmm13
    maxsd   %xmm6, %xmm13

    # e' = max(E' - 0.5*(vx'^2 + vy'^2 + vz'^2), smalle)
    movsd   %xmm10, %xmm14
    mulsd   %xmm10, %xmm14
    movsd   %xmm11, %xmm15
    mulsd   %xmm11, %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm12, %xmm15
    mulsd   %xmm12, %xmm15
    addsd   %xmm15, %xmm14
    mulsd   .Lhalf(%rip), %xmm14
    movsd   %xmm13, %xmm15
    subsd   %xmm14, %xmm15
    maxsd   %xmm6, %xmm15

    # Store all six output values.  The old internal energy was never read.
    movsd   %xmm9,  0(%rdx)
    movsd   %xmm10, 8(%rdx)
    movsd   %xmm11, 16(%rdx)
    movsd   %xmm12, 24(%rdx)
    movsd   %xmm13, 32(%rdx)
    movsd   %xmm15, 40(%rdx)

    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jne     .Lcell_loop

.Ldone:
    ret
    .size spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .p2align 4
.Lsign_mask:
    .quad   0x8000000000000000
    .quad   0
.Lhalf:
    .quad   0x3fe0000000000000

    .section .note.GNU-stack,"",@progbits
