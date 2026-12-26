    .section .rodata
    .align 8
.LC_half:
    .quad 0x3fe0000000000000   # 0.5 as IEEE-754 double

    .text
    .globl spark_rkupdate
    .type spark_rkupdate,@function
spark_rkupdate:
    # rdi = n
    # rsi = s0
    # rdx = s
    # rcx = flux
    # xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
    # xmm5 = smalldens, xmm6 = smalle

    divsd   %xmm1, %xmm0        # xmm0 = dt/dx
    mulsd   %xmm0, %xmm4        # xmm4 = coef = c3*(dt/dx)
    movsd   .LC_half(%rip), %xmm1   # xmm1 = 0.5 (persistent constant)

.Lloop:
    movsd   (%rsi), %xmm7       # rho0
    movsd   (%rdx), %xmm8       # rho

    # ---- k = 0 (density) ----
    movsd   %xmm7, %xmm9
    mulsd   %xmm2, %xmm9        # c1*rho0
    movsd   %xmm8, %xmm0
    mulsd   %xmm3, %xmm0        # c2*rho
    addsd   %xmm0, %xmm9
    movsd   40(%rcx), %xmm0
    subsd   (%rcx), %xmm0       # diff0
    mulsd   %xmm4, %xmm0
    subsd   %xmm0, %xmm9        # W0

    # ---- k = 1 (x-momentum) ----
    movsd   8(%rsi), %xmm14
    movsd   8(%rdx), %xmm15
    mulsd   %xmm7, %xmm14       # U0_1
    mulsd   %xmm8, %xmm15       # Us_1
    movsd   %xmm14, %xmm10
    mulsd   %xmm2, %xmm10
    movsd   %xmm15, %xmm0
    mulsd   %xmm3, %xmm0
    addsd   %xmm0, %xmm10
    movsd   48(%rcx), %xmm0
    subsd   8(%rcx), %xmm0
    mulsd   %xmm4, %xmm0
    subsd   %xmm0, %xmm10       # W1

    # ---- k = 2 (y-momentum) ----
    movsd   16(%rsi), %xmm14
    movsd   16(%rdx), %xmm15
    mulsd   %xmm7, %xmm14
    mulsd   %xmm8, %xmm15
    movsd   %xmm14, %xmm11
    mulsd   %xmm2, %xmm11
    movsd   %xmm15, %xmm0
    mulsd   %xmm3, %xmm0
    addsd   %xmm0, %xmm11
    movsd   56(%rcx), %xmm0
    subsd   16(%rcx), %xmm0
    mulsd   %xmm4, %xmm0
    subsd   %xmm0, %xmm11       # W2

    # ---- k = 3 (z-momentum) ----
    movsd   24(%rsi), %xmm14
    movsd   24(%rdx), %xmm15
    mulsd   %xmm7, %xmm14
    mulsd   %xmm8, %xmm15
    movsd   %xmm14, %xmm12
    mulsd   %xmm2, %xmm12
    movsd   %xmm15, %xmm0
    mulsd   %xmm3, %xmm0
    addsd   %xmm0, %xmm12
    movsd   64(%rcx), %xmm0
    subsd   24(%rcx), %xmm0
    mulsd   %xmm4, %xmm0
    subsd   %xmm0, %xmm12       # W3

    # ---- k = 4 (energy) ----
    movsd   32(%rsi), %xmm14
    movsd   32(%rdx), %xmm15
    mulsd   %xmm7, %xmm14       # U0_4 = rho0*E0
    mulsd   %xmm8, %xmm15       # Us_4 = rho*E
    movsd   %xmm14, %xmm13
    mulsd   %xmm2, %xmm13
    movsd   %xmm15, %xmm0
    mulsd   %xmm3, %xmm0
    addsd   %xmm0, %xmm13
    movsd   72(%rcx), %xmm0
    subsd   32(%rcx), %xmm0
    mulsd   %xmm4, %xmm0
    subsd   %xmm0, %xmm13       # W4

    # rho' = max(W0, smalldens)
    maxsd   %xmm5, %xmm9        # xmm9 = rho'

    # velocities
    divsd   %xmm9, %xmm10       # vx' = W1/rho'
    divsd   %xmm9, %xmm11       # vy' = W2/rho'
    divsd   %xmm9, %xmm12       # vz' = W3/rho'

    # E' = max(W4/rho', smalle)
    divsd   %xmm9, %xmm13
    maxsd   %xmm6, %xmm13       # E'

    # speed^2 = vx'^2+vy'^2+vz'^2
    movsd   %xmm10, %xmm0
    mulsd   %xmm10, %xmm0
    movsd   %xmm11, %xmm14
    mulsd   %xmm11, %xmm14
    addsd   %xmm14, %xmm0
    movsd   %xmm12, %xmm14
    mulsd   %xmm12, %xmm14
    addsd   %xmm14, %xmm0

    mulsd   %xmm1, %xmm0         # 0.5*speed^2
    movsd   %xmm13, %xmm14
    subsd   %xmm0, %xmm14        # E' - 0.5*speed^2
    maxsd   %xmm6, %xmm14        # e' = max(..., smalle)

    # store results
    movsd   %xmm9, (%rdx)
    movsd   %xmm10, 8(%rdx)
    movsd   %xmm11, 16(%rdx)
    movsd   %xmm12, 24(%rdx)
    movsd   %xmm13, 32(%rdx)
    movsd   %xmm14, 40(%rdx)

    add     $48, %rsi
    add     $48, %rdx
    add     $40, %rcx
    dec     %rdi
    jnz     .Lloop

    ret
    .size spark_rkupdate, .-spark_rkupdate
