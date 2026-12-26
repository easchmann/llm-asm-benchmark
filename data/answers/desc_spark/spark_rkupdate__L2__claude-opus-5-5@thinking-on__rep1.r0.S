    .text
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function
# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle)
# rdi = n, rsi = s0, rdx = s, rcx = flux
# xmm0 = dt, xmm1 = dx, xmm2 = c1 (a), xmm3 = c2 (b), xmm4 = c3 (c)
# xmm5 = smalldens, xmm6 = smalle
spark_rkupdate:
    testq   %rdi, %rdi
    jle     .Ldone

    movapd  %xmm4, %xmm7
    mulsd   %xmm0, %xmm7            # theta = c3*dt
    movsd   .Lhalf(%rip), %xmm8     # 0.5

.Lloop:
    movsd   0(%rsi), %xmm9          # rho0
    movsd   0(%rdx), %xmm10         # rhos

    # ---- density ----
    movsd   40(%rcx), %xmm11
    subsd   0(%rcx), %xmm11
    divsd   %xmm1, %xmm11
    mulsd   %xmm7, %xmm11           # theta*DF
    movapd  %xmm2, %xmm12
    mulsd   %xmm9, %xmm12           # a*rho0
    movapd  %xmm3, %xmm13
    mulsd   %xmm10, %xmm13          # b*rhos
    addsd   %xmm13, %xmm12
    subsd   %xmm11, %xmm12          # rho~
    maxsd   %xmm5, %xmm12           # rho+ = max(rho~, smalldens)
    movapd  %xmm12, %xmm14          # rho+

    # ---- x momentum ----
    movsd   48(%rcx), %xmm11
    subsd   8(%rcx), %xmm11
    divsd   %xmm1, %xmm11
    mulsd   %xmm7, %xmm11
    movsd   8(%rsi), %xmm12
    mulsd   %xmm9, %xmm12
    mulsd   %xmm2, %xmm12
    movsd   8(%rdx), %xmm13
    mulsd   %xmm10, %xmm13
    mulsd   %xmm3, %xmm13
    addsd   %xmm13, %xmm12
    subsd   %xmm11, %xmm12
    divsd   %xmm14, %xmm12
    movapd  %xmm12, %xmm0           # ux
    movsd   %xmm12, 8(%rdx)

    # ---- y momentum ----
    movsd   56(%rcx), %xmm11
    subsd   16(%rcx), %xmm11
    divsd   %xmm1, %xmm11
    mulsd   %xmm7, %xmm11
    movsd   16(%rsi), %xmm12
    mulsd   %xmm9, %xmm12
    mulsd   %xmm2, %xmm12
    movsd   16(%rdx), %xmm13
    mulsd   %xmm10, %xmm13
    mulsd   %xmm3, %xmm13
    addsd   %xmm13, %xmm12
    subsd   %xmm11, %xmm12
    divsd   %xmm14, %xmm12
    movapd  %xmm12, %xmm4           # uy
    movsd   %xmm12, 16(%rdx)

    # ---- z momentum ----
    movsd   64(%rcx), %xmm11
    subsd   24(%rcx), %xmm11
    divsd   %xmm1, %xmm11
    mulsd   %xmm7, %xmm11
    movsd   24(%rsi), %xmm12
    mulsd   %xmm9, %xmm12
    mulsd   %xmm2, %xmm12
    movsd   24(%rdx), %xmm13
    mulsd   %xmm10, %xmm13
    mulsd   %xmm3, %xmm13
    addsd   %xmm13, %xmm12
    subsd   %xmm11, %xmm12
    divsd   %xmm14, %xmm12
    movapd  %xmm12, %xmm15          # uz
    movsd   %xmm12, 24(%rdx)

    # ---- energy ----
    movsd   72(%rcx), %xmm11
    subsd   32(%rcx), %xmm11
    divsd   %xmm1, %xmm11
    mulsd   %xmm7, %xmm11
    movsd   32(%rsi), %xmm12
    mulsd   %xmm9, %xmm12
    mulsd   %xmm2, %xmm12
    movsd   32(%rdx), %xmm13
    mulsd   %xmm10, %xmm13
    mulsd   %xmm3, %xmm13
    addsd   %xmm13, %xmm12
    subsd   %xmm11, %xmm12          # E~
    divsd   %xmm14, %xmm12          # E~/rho+
    maxsd   %xmm6, %xmm12           # q+ = max(emin, E~/rho+)
    movsd   %xmm12, 32(%rdx)

    # ---- kinetic & internal energy ----
    movapd  %xmm0, %xmm13
    mulsd   %xmm0, %xmm13
    movapd  %xmm4, %xmm11
    mulsd   %xmm4, %xmm11
    addsd   %xmm11, %xmm13
    movapd  %xmm15, %xmm11
    mulsd   %xmm15, %xmm11
    addsd   %xmm11, %xmm13
    mulsd   %xmm8, %xmm13           # k+
    subsd   %xmm13, %xmm12          # q+ - k+
    maxsd   %xmm6, %xmm12           # e+
    movsd   %xmm12, 40(%rdx)

    movsd   %xmm14, 0(%rdx)         # rho+

    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jnz     .Lloop

.Ldone:
    ret
    .size   spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align  8
.Lhalf:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
