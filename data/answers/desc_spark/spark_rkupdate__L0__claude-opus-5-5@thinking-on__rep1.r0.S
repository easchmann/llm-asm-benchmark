    .text
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function
# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle)
# rdi = n, rsi = s0, rdx = s, rcx = flux
# xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
# xmm5 = smalldens, xmm6 = smalle
spark_rkupdate:
    divsd   %xmm1, %xmm0            # r = dt / dx
    movapd  %xmm0, %xmm1            # xmm1 = r
    testq   %rdi, %rdi
    jle     .Ldone

.Lloop:
    movsd   0(%rsi), %xmm7          # a0 = s0 density
    movsd   0(%rdx), %xmm8          # b0 = s density

    # ---- v = 0 (density) -> xmm9
    movapd  %xmm7, %xmm9
    mulsd   %xmm2, %xmm9            # c1*u0
    movapd  %xmm8, %xmm14
    mulsd   %xmm3, %xmm14           # c2*us
    addsd   %xmm14, %xmm9
    movsd   40(%rcx), %xmm14
    subsd   0(%rcx), %xmm14         # fr - fl
    mulsd   %xmm1, %xmm14           # r*(...)
    mulsd   %xmm4, %xmm14           # c3*(...)
    subsd   %xmm14, %xmm9

    # ---- v = 1 -> xmm10
    movsd   8(%rsi), %xmm10
    mulsd   %xmm7, %xmm10
    mulsd   %xmm2, %xmm10
    movsd   8(%rdx), %xmm14
    mulsd   %xmm8, %xmm14
    mulsd   %xmm3, %xmm14
    addsd   %xmm14, %xmm10
    movsd   48(%rcx), %xmm14
    subsd   8(%rcx), %xmm14
    mulsd   %xmm1, %xmm14
    mulsd   %xmm4, %xmm14
    subsd   %xmm14, %xmm10

    # ---- v = 2 -> xmm11
    movsd   16(%rsi), %xmm11
    mulsd   %xmm7, %xmm11
    mulsd   %xmm2, %xmm11
    movsd   16(%rdx), %xmm14
    mulsd   %xmm8, %xmm14
    mulsd   %xmm3, %xmm14
    addsd   %xmm14, %xmm11
    movsd   56(%rcx), %xmm14
    subsd   16(%rcx), %xmm14
    mulsd   %xmm1, %xmm14
    mulsd   %xmm4, %xmm14
    subsd   %xmm14, %xmm11

    # ---- v = 3 -> xmm12
    movsd   24(%rsi), %xmm12
    mulsd   %xmm7, %xmm12
    mulsd   %xmm2, %xmm12
    movsd   24(%rdx), %xmm14
    mulsd   %xmm8, %xmm14
    mulsd   %xmm3, %xmm14
    addsd   %xmm14, %xmm12
    movsd   64(%rcx), %xmm14
    subsd   24(%rcx), %xmm14
    mulsd   %xmm1, %xmm14
    mulsd   %xmm4, %xmm14
    subsd   %xmm14, %xmm12

    # ---- v = 4 -> xmm13
    movsd   32(%rsi), %xmm13
    mulsd   %xmm7, %xmm13
    mulsd   %xmm2, %xmm13
    movsd   32(%rdx), %xmm14
    mulsd   %xmm8, %xmm14
    mulsd   %xmm3, %xmm14
    addsd   %xmm14, %xmm13
    movsd   72(%rcx), %xmm14
    subsd   32(%rcx), %xmm14
    mulsd   %xmm1, %xmm14
    mulsd   %xmm4, %xmm14
    subsd   %xmm14, %xmm13

    # rho = u0 > smalldens ? u0 : smalldens
    maxsd   %xmm5, %xmm9

    divsd   %xmm9, %xmm10           # vx
    divsd   %xmm9, %xmm11           # vy
    divsd   %xmm9, %xmm12           # vz
    divsd   %xmm9, %xmm13           # e

    # e = smalle > e ? smalle : e
    movapd  %xmm6, %xmm14
    maxsd   %xmm13, %xmm14          # xmm14 = e

    # kinetic = 0.5*((vx*vx + vy*vy) + vz*vz)
    movapd  %xmm10, %xmm15
    mulsd   %xmm10, %xmm15
    movapd  %xmm11, %xmm0
    mulsd   %xmm11, %xmm0
    addsd   %xmm0, %xmm15
    movapd  %xmm12, %xmm0
    mulsd   %xmm12, %xmm0
    addsd   %xmm0, %xmm15
    mulsd   .Lhalf(%rip), %xmm15

    movapd  %xmm14, %xmm7
    subsd   %xmm15, %xmm7           # ei
    movapd  %xmm6, %xmm0
    maxsd   %xmm7, %xmm0            # smalle > ei ? smalle : ei

    movsd   %xmm9, 0(%rdx)
    movsd   %xmm10, 8(%rdx)
    movsd   %xmm11, 16(%rdx)
    movsd   %xmm12, 24(%rdx)
    movsd   %xmm14, 32(%rdx)
    movsd   %xmm0, 40(%rdx)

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
