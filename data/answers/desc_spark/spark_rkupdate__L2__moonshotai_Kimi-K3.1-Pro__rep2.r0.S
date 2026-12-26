    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

spark_rkupdate:
    # Arguments:
    #   rdi = n, rsi = s0, rdx = s, rcx = flux
    #   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2
    #   xmm4 = c3, xmm5 = smalldens, xmm6 = smalle
    #
    # Persistent register assignments:
    #   xmm6  = dx
    #   xmm7  = theta = c3 * dt
    #   xmm8  = c1
    #   xmm9  = c2
    #   xmm10 = smalldens
    #   xmm11 = smalle
    #   xmm12 = rho+
    #   xmm13 = vx+
    #   xmm14 = vy+
    #   xmm15 = vz+

    movapd  %xmm4, %xmm7
    mulsd   %xmm0, %xmm7
    movapd  %xmm2, %xmm8
    movapd  %xmm3, %xmm9
    movapd  %xmm5, %xmm10
    movapd  %xmm6, %xmm11
    movapd  %xmm1, %xmm6

    .p2align 4
.Lcell_loop:
    # rho~ = c1*rho0 + c2*rhos - theta*(Fmass+ - Fmass-)/dx
    movsd   0(%rsi), %xmm0
    mulsd   %xmm8, %xmm0
    movsd   0(%rdx), %xmm1
    mulsd   %xmm9, %xmm1
    addsd   %xmm1, %xmm0

    movsd   40(%rcx), %xmm1
    subsd   0(%rcx), %xmm1
    divsd   %xmm6, %xmm1
    mulsd   %xmm7, %xmm1
    subsd   %xmm1, %xmm0

    # rho+ = max(rho~, smalldens)
    maxsd   %xmm10, %xmm0
    movapd  %xmm0, %xmm12

    # x-momentum and vx+ = mx~/rho+
    movsd   0(%rsi), %xmm0
    mulsd   8(%rsi), %xmm0
    mulsd   %xmm8, %xmm0
    movsd   0(%rdx), %xmm1
    mulsd   8(%rdx), %xmm1
    mulsd   %xmm9, %xmm1
    addsd   %xmm1, %xmm0

    movsd   48(%rcx), %xmm1
    subsd   8(%rcx), %xmm1
    divsd   %xmm6, %xmm1
    mulsd   %xmm7, %xmm1
    subsd   %xmm1, %xmm0

    divsd   %xmm12, %xmm0
    movapd  %xmm0, %xmm13
    movsd   %xmm0, 8(%rdx)

    # y-momentum and vy+ = my~/rho+
    movsd   0(%rsi), %xmm0
    mulsd   16(%rsi), %xmm0
    mulsd   %xmm8, %xmm0
    movsd   0(%rdx), %xmm1
    mulsd   16(%rdx), %xmm1
    mulsd   %xmm9, %xmm1
    addsd   %xmm1, %xmm0

    movsd   56(%rcx), %xmm1
    subsd   16(%rcx), %xmm1
    divsd   %xmm6, %xmm1
    mulsd   %xmm7, %xmm1
    subsd   %xmm1, %xmm0

    divsd   %xmm12, %xmm0
    movapd  %xmm0, %xmm14
    movsd   %xmm0, 16(%rdx)

    # z-momentum and vz+ = mz~/rho+
    movsd   0(%rsi), %xmm0
    mulsd   24(%rsi), %xmm0
    mulsd   %xmm8, %xmm0
    movsd   0(%rdx), %xmm1
    mulsd   24(%rdx), %xmm1
    mulsd   %xmm9, %xmm1
    addsd   %xmm1, %xmm0

    movsd   64(%rcx), %xmm1
    subsd   24(%rcx), %xmm1
    divsd   %xmm6, %xmm1
    mulsd   %xmm7, %xmm1
    subsd   %xmm1, %xmm0

    divsd   %xmm12, %xmm0
    movapd  %xmm0, %xmm15
    movsd   %xmm0, 24(%rdx)

    # E~ = c1*rho0*q0 + c2*rhos*qs - theta*(Fenergy+ - Fenergy-)/dx
    movsd   0(%rsi), %xmm0
    mulsd   32(%rsi), %xmm0
    mulsd   %xmm8, %xmm0
    movsd   0(%rdx), %xmm1
    mulsd   32(%rdx), %xmm1
    mulsd   %xmm9, %xmm1
    addsd   %xmm1, %xmm0

    movsd   72(%rcx), %xmm1
    subsd   32(%rcx), %xmm1
    divsd   %xmm6, %xmm1
    mulsd   %xmm7, %xmm1
    subsd   %xmm1, %xmm0

    # q+ = max(smalle, E~/rho+)
    divsd   %xmm12, %xmm0
    maxsd   %xmm11, %xmm0
    movsd   %xmm0, 32(%rdx)

    # k+ = 0.5 * (vx+^2 + vy+^2 + vz+^2)
    movapd  %xmm13, %xmm1
    mulsd   %xmm13, %xmm1
    movapd  %xmm14, %xmm2
    mulsd   %xmm14, %xmm2
    addsd   %xmm2, %xmm1
    movapd  %xmm15, %xmm2
    mulsd   %xmm15, %xmm2
    addsd   %xmm2, %xmm1
    mulsd   .LC_half(%rip), %xmm1

    # e+ = max(smalle, q+ - k+)
    subsd   %xmm1, %xmm0
    maxsd   %xmm11, %xmm0
    movsd   %xmm0, 40(%rdx)

    # Delaying this store ensures all momentum/energy calculations used
    # the original input density in s.
    movsd   %xmm12, 0(%rdx)

    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jnz     .Lcell_loop

    ret
    .size spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .p2align 3
.LC_half:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
