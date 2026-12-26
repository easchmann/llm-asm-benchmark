    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function
# double spark_cfldt(long n, const double *q, double dx, double cfl)
#   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
spark_cfldt:
    # inv = 1.0 / dx
    movabsq $0x3FF0000000000000, %rax
    movq    %rax, %xmm2
    divsd   %xmm0, %xmm2            # xmm2 = inv

    pxor    %xmm3, %xmm3            # xmm3 = maxrate = 0.0
    pxor    %xmm4, %xmm4
    mulsd   %xmm1, %xmm4            # xmm4 = maxrate * cfl

    pcmpeqd %xmm5, %xmm5
    psrlq   $1, %xmm5               # xmm5 = abs mask 0x7FFF...

    testq   %rdi, %rdi
    jle     .Ldone

.Lloop:
    movsd   8(%rsi), %xmm6          # VELX
    andpd   %xmm5, %xmm6            # u = |VELX|
    movsd   40(%rsi), %xmm7         # GAMC
    mulsd   32(%rsi), %xmm7         # GAMC * PRES
    divsd   (%rsi), %xmm7           # / DENS
    sqrtsd  %xmm7, %xmm7
    addsd   %xmm7, %xmm6            # u + sqrt(...)
    mulsd   %xmm2, %xmm6            # rate = (...) * inv
    movapd  %xmm6, %xmm7
    mulsd   %xmm1, %xmm7            # rate * cfl
    ucomisd %xmm4, %xmm7            # rate*cfl > maxrate*cfl ?
    jbe     .Lnext                  # not greater (or unordered)
    movapd  %xmm6, %xmm3            # maxrate = rate
    movapd  %xmm7, %xmm4            # maxrate*cfl cached
.Lnext:
    addq    $56, %rsi
    decq    %rdi
    jnz     .Lloop

.Ldone:
    pxor    %xmm0, %xmm0
    ucomisd %xmm0, %xmm3
    jne     .Ldiv
    jp      .Ldiv
    movabsq $0x7FEFFFFFFFFFFFFF, %rax   # DBL_MAX
    movq    %rax, %xmm0
    ret
.Ldiv:
    movapd  %xmm1, %xmm0
    divsd   %xmm3, %xmm0            # cfl / maxrate
    ret
    .size   spark_cfldt, .-spark_cfldt
    .section .note.GNU-stack,"",@progbits
