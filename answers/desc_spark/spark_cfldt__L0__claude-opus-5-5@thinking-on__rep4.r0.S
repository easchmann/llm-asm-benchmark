    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function
# double spark_cfldt(long n, const double *q, double dx, double cfl)
#   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
spark_cfldt:
    # inv = 1.0 / dx  -> xmm7
    movabsq $0x3FF0000000000000, %rax
    movq    %rax, %xmm7
    divsd   %xmm0, %xmm7

    # abs mask -> xmm8
    movabsq $0x7FFFFFFFFFFFFFFF, %rax
    movq    %rax, %xmm8

    # maxrate = 0.0 -> xmm2
    xorpd   %xmm2, %xmm2

    testq   %rdi, %rdi
    jle     .Ldone

.Lloop:
    movsd   8(%rsi), %xmm3          # c[VELX]
    andpd   %xmm8, %xmm3            # u = |velx|
    movsd   40(%rsi), %xmm4         # c[GAMC]
    mulsd   32(%rsi), %xmm4         # gamc * pres
    divsd   0(%rsi), %xmm4          # / dens
    sqrtsd  %xmm4, %xmm4
    addsd   %xmm4, %xmm3            # u + sqrt(...)
    mulsd   %xmm7, %xmm3            # rate

    movapd  %xmm3, %xmm5
    mulsd   %xmm1, %xmm5            # rate * cfl
    movapd  %xmm2, %xmm6
    mulsd   %xmm1, %xmm6            # maxrate * cfl
    ucomisd %xmm6, %xmm5
    jbe     .Lnoupd                 # not (rate*cfl > maxrate*cfl), incl. unordered
    movapd  %xmm3, %xmm2            # maxrate = rate
.Lnoupd:
    addq    $56, %rsi
    decq    %rdi
    jnz     .Lloop

.Ldone:
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm2
    jp      .Ldivide                # NaN: != 0 is true
    jne     .Ldivide
    movabsq $0x7FEFFFFFFFFFFFFF, %rax   # DBL_MAX
    movq    %rax, %xmm0
    ret

.Ldivide:
    movapd  %xmm1, %xmm0
    divsd   %xmm2, %xmm0            # cfl / maxrate
    ret

    .size   spark_cfldt, .-spark_cfldt
    .section .note.GNU-stack,"",@progbits
