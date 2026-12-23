    .section .rodata
    .align 8
.LC0:
    .double 0.5

    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function
spark_rkupdate:
    # Arguments:
    #   rdi = n
    #   rsi = s0
    #   rdx = s
    #   rcx = flux
    #   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
    #   xmm5 = smalldens, xmm6 = smalle

    mulsd   %xmm0, %xmm4        # xmm4 = theta = c3*dt
    movsd   %xmm4, %xmm12       # xmm12 = theta
    movsd   %xmm1, %xmm9        # xmm9 = dx
    movsd   %xmm2, %xmm10       # xmm10 = c1
    movsd   %xmm3, %xmm11       # xmm11 = c2
    movsd   %xmm5, %xmm13       # xmm13 = smalldens
    movsd   %xmm6, %xmm14       # xmm14 = smalle

    leaq    .LC0(%rip), %rax
    movsd   (%rax), %xmm8       # xmm8 = 0.5

    movq    %rdi, %r8           # r8 = n
    xorq    %r9, %r9            # r9 = i = 0

.Lloop:
    cmpq    %r8, %r9
    jge     .Ldone

    # ---- mass component ----
    movsd   40(%rcx), %xmm7
    subsd   (%rcx), %xmm7
    divsd   %xmm9, %xmm7
    mulsd   %xmm12, %xmm7        # xmm7 = theta*DF_mass

    movsd   (%rsi), %xmm0
    mulsd   %xmm10, %xmm0
    movsd   (%rdx), %xmm5
    mulsd   %xmm11, %xmm5
    addsd   %xmm5, %xmm0
    subsd   %xmm7, %xmm0        # xmm0 = rho~

    # ---- x-momentum component ----
    movsd   48(%rcx), %xmm7
    subsd   8(%rcx), %xmm7
    divsd   %xmm9, %xmm7
    mulsd   %xmm12, %xmm7

    movsd   (%rsi), %xmm1
    mulsd   8(%rsi), %xmm1
    mulsd   %xmm10, %xmm1
    movsd   (%rdx), %xmm5
    mulsd   8(%rdx), %xmm5
    mulsd   %xmm11, %xmm5
    addsd   %xmm5, %xmm1
    subsd   %xmm7, %xmm1        # xmm1 = mx~

    # ---- y-momentum component ----
    movsd   56(%rcx), %xmm7
    subsd   16(%rcx), %xmm7
    divsd   %xmm9, %xmm7
    mulsd   %xmm12, %xmm7

    movsd   (%rsi), %xmm2
    mulsd   16(%rsi), %xmm2
    mulsd   %xmm10, %xmm2
    movsd   (%rdx), %xmm5
    mulsd   16(%rdx), %xmm5
    mulsd   %xmm11, %xmm5
    addsd   %xmm5, %xmm2
    subsd   %xmm7, %xmm2        # xmm2 = my~

    # ---- z-momentum component ----
    movsd   64(%rcx), %xmm7
    subsd   24(%rcx), %xmm7
    divsd   %xmm9, %xmm7
    mulsd   %xmm12, %xmm7

    movsd   (%rsi), %xmm3
    mulsd   24(%rsi), %xmm3
    mulsd   %xmm10, %xmm3
    movsd   (%rdx), %xmm5
    mulsd   24(%rdx), %xmm5
    mulsd   %xmm11, %xmm5
    addsd   %xmm5, %xmm3
    subsd   %xmm7, %xmm3        # xmm3 = mz~

    # ---- energy component ----
    movsd   72(%rcx), %xmm7
    subsd   32(%rcx), %xmm7
    divsd   %xmm9, %xmm7
    mulsd   %xmm12, %xmm7

    movsd   (%rsi), %xmm4
    mulsd   32(%rsi), %xmm4
    mulsd   %xmm10, %xmm4
    movsd   (%rdx), %xmm5
    mulsd   32(%rdx), %xmm5
    mulsd   %xmm11, %xmm5
    addsd   %xmm5, %xmm4
    subsd   %xmm7, %xmm4        # xmm4 = E~

    # ---- finalize ----
    maxsd   %xmm13, %xmm0       # rho+ = max(rho~, smalldens)

    divsd   %xmm0, %xmm1        # ux = mx~/rho+
    divsd   %xmm0, %xmm2        # uy = my~/rho+
    divsd   %xmm0, %xmm3        # uz = mz~/rho+
    divsd   %xmm0, %xmm4        # q~ = E~/rho+
    maxsd   %xmm14, %xmm4       # q+ = max(q~, smalle)

    movsd   %xmm1, %xmm5
    mulsd   %xmm1, %xmm5        # ux^2
    movsd   %xmm2, %xmm6
    mulsd   %xmm2, %xmm6        # uy^2
    addsd   %xmm6, %xmm5
    movsd   %xmm3, %xmm6
    mulsd   %xmm3, %xmm6        # uz^2
    addsd   %xmm6, %xmm5        # |u|^2
    mulsd   %xmm8, %xmm5        # k+ = 0.5*|u|^2

    movsd   %xmm4, %xmm6
    subsd   %xmm5, %xmm6        # e~ = q+ - k+
    maxsd   %xmm14, %xmm6       # e+ = max(e~, smalle)

    movsd   %xmm0, (%rdx)
    movsd   %xmm1, 8(%rdx)
    movsd   %xmm2, 16(%rdx)
    movsd   %xmm3, 24(%rdx)
    movsd   %xmm4, 32(%rdx)
    movsd   %xmm6, 40(%rdx)

    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    incq    %r9
    jmp     .Lloop

.Ldone:
    ret

    .size spark_rkupdate, .-spark_rkupdate
