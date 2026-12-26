    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function
# double spark_cfldt(long n, const double *q, double dx, double cfl)
# rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
spark_cfldt:
    movsd   .LC_one(%rip), %xmm2
    divsd   %xmm0, %xmm2            # inv = 1.0 / dx
    xorpd   %xmm3, %xmm3            # maxrate = 0.0
    movapd  .LC_absmask(%rip), %xmm8

    testq   %rdi, %rdi
    jle     .Ldone

.Lloop:
    movsd   8(%rsi), %xmm4          # c[VELX]
    andpd   %xmm8, %xmm4            # u = |c[VELX]|
    movsd   40(%rsi), %xmm5         # c[GAMC]
    mulsd   32(%rsi), %xmm5         # c[GAMC] * c[PRES]
    divsd   (%rsi), %xmm5           # / c[DENS]
    sqrtsd  %xmm5, %xmm5
    addsd   %xmm5, %xmm4            # u + sqrt(...)
    mulsd   %xmm2, %xmm4            # rate = (...) * inv

    movapd  %xmm4, %xmm6
    mulsd   %xmm1, %xmm6            # rate * cfl
    movapd  %xmm3, %xmm7
    mulsd   %xmm1, %xmm7            # maxrate * cfl
    ucomisd %xmm7, %xmm6
    jbe     .Lskip                  # not (rate*cfl > maxrate*cfl), incl. unordered
    movapd  %xmm4, %xmm3            # maxrate = rate
.Lskip:
    addq    $56, %rsi
    decq    %rdi
    jnz     .Lloop

.Ldone:
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm3
    jp      .Ldiv                   # NaN != 0.0 -> true
    jne     .Ldiv
    movsd   .LC_dblmax(%rip), %xmm0
    ret
.Ldiv:
    movapd  %xmm1, %xmm0
    divsd   %xmm3, %xmm0            # cfl / maxrate
    ret
    .size   spark_cfldt, .-spark_cfldt

    .section .rodata
    .align  16
.LC_absmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
    .align  8
.LC_one:
    .quad   0x3ff0000000000000      # 1.0
.LC_dblmax:
    .quad   0x7fefffffffffffff      # DBL_MAX

    .section .note.GNU-stack,"",@progbits
