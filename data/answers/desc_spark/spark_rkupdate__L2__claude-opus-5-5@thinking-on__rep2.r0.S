    .text
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function
# rdi=n, rsi=s0, rdx=s, rcx=flux
# xmm0=dt, xmm1=dx, xmm2=c1, xmm3=c2, xmm4=c3, xmm5=smalldens, xmm6=smalle
spark_rkupdate:
    testq   %rdi, %rdi
    jle     .Ldone
    mulsd   %xmm0, %xmm4            # theta = c3*dt
    movsd   .Lhalf(%rip), %xmm7     # 0.5

.Lloop:
    movsd   0(%rsi), %xmm11         # rho0
    movsd   0(%rdx), %xmm13         # rhos

    # ---- density ----
    movsd   40(%rcx), %xmm8
    subsd   0(%rcx), %xmm8
    divsd   %xmm1, %xmm8
    mulsd   %xmm4, %xmm8            # theta*DF
    movapd  %xmm11, %xmm9
    mulsd   %xmm2, %xmm9            # a*rho0
    movapd  %xmm13, %xmm10
    mulsd   %xmm3, %xmm10           # b*rhos
    addsd   %xmm10, %xmm9
    subsd   %xmm8, %xmm9            # rho~
    maxsd   %xmm5, %xmm9            # rho+
    movsd   %xmm9, 0(%rdx)

    xorpd   %xmm15, %xmm15          # kinetic accumulator (sum of squares)

    # ---- x-momentum ----
    movsd   8(%rsi), %xmm10
    mulsd   %xmm11, %xmm10
    mulsd   %xmm2, %xmm10
    movsd   8(%rdx), %xmm12
    mulsd   %xmm13, %xmm12
    mulsd   %xmm3, %xmm12
    addsd   %xmm12, %xmm10
    movsd   48(%rcx), %xmm8
    subsd   8(%rcx), %xmm8
    divsd   %xmm1, %xmm8
    mulsd   %xmm4, %xmm8
    subsd   %xmm8, %xmm10
    divsd   %xmm9, %xmm10           # ux
    movsd   %xmm10, 8(%rdx)
    movapd  %xmm10, %xmm15
    mulsd   %xmm10, %xmm15          # ux*ux

    # ---- y-momentum ----
    movsd   16(%rsi), %xmm10
    mulsd   %xmm11, %xmm10
    mulsd   %xmm2, %xmm10
    movsd   16(%rdx), %xmm12
    mulsd   %xmm13, %xmm12
    mulsd   %xmm3, %xmm12
    addsd   %xmm12, %xmm10
    movsd   56(%rcx), %xmm8
    subsd   16(%rcx), %xmm8
    divsd   %xmm1, %xmm8
    mulsd   %xmm4, %xmm8
    subsd   %xmm8, %xmm10
    divsd   %xmm9, %xmm10           # uy
    movsd   %xmm10, 16(%rdx)
    mulsd   %xmm10, %xmm10
    addsd   %xmm10, %xmm15

    # ---- z-momentum ----
    movsd   24(%rsi), %xmm10
    mulsd   %xmm11, %xmm10
    mulsd   %xmm2, %xmm10
    movsd   24(%rdx), %xmm12
    mulsd   %xmm13, %xmm12
    mulsd   %xmm3, %xmm12
    addsd   %xmm12, %xmm10
    movsd   64(%rcx), %xmm8
    subsd   24(%rcx), %xmm8
    divsd   %xmm1, %xmm8
    mulsd   %xmm4, %xmm8
    subsd   %xmm8, %xmm10
    divsd   %xmm9, %xmm10           # uz
    movsd   %xmm10, 24(%rdx)
    mulsd   %xmm10, %xmm10
    addsd   %xmm10, %xmm15
    mulsd   %xmm7, %xmm15           # k+

    # ---- energy ----
    movsd   32(%rsi), %xmm10
    mulsd   %xmm11, %xmm10
    mulsd   %xmm2, %xmm10
    movsd   32(%rdx), %xmm12
    mulsd   %xmm13, %xmm12
    mulsd   %xmm3, %xmm12
    addsd   %xmm12, %xmm10
    movsd   72(%rcx), %xmm8
    subsd   32(%rcx), %xmm8
    divsd   %xmm1, %xmm8
    mulsd   %xmm4, %xmm8
    subsd   %xmm8, %xmm10
    divsd   %xmm9, %xmm10           # E~/rho+
    maxsd   %xmm6, %xmm10           # q+
    movsd   %xmm10, 32(%rdx)
    subsd   %xmm15, %xmm10          # q+ - k+
    maxsd   %xmm6, %xmm10           # e+
    movsd   %xmm10, 40(%rdx)

    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jnz     .Lloop

.Ldone:
    ret
    .size   spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
