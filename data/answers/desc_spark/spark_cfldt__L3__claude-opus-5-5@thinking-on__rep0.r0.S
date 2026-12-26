    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function
# double spark_cfldt(long n, const double *q, double dx, double cfl)
#   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
spark_cfldt:
    # xmm2 = 1/dx
    movabs  $0x3ff0000000000000, %rax
    movq    %rax, %xmm2
    divsd   %xmm0, %xmm2

    # xmm6 = mask that clears the sign bit (for fabs)
    movabs  $0x7fffffffffffffff, %rax
    movq    %rax, %xmm6

    # xmm3 = largest rate so far
    xorpd   %xmm3, %xmm3

    testq   %rdi, %rdi
    jle     .Ldone

.Lloop:
    # sound speed = sqrt(gamma * p / rho)
    movsd   40(%rsi), %xmm4
    mulsd   32(%rsi), %xmm4
    divsd   (%rsi), %xmm4
    sqrtsd  %xmm4, %xmm4

    # |vx|
    movsd   8(%rsi), %xmm5
    andpd   %xmm6, %xmm5

    # rate = (|vx| + cs) * (1/dx)
    addsd   %xmm4, %xmm5
    mulsd   %xmm2, %xmm5
    maxsd   %xmm5, %xmm3

    addq    $56, %rsi
    decq    %rdi
    jnz     .Lloop

.Ldone:
    xorpd   %xmm4, %xmm4
    ucomisd %xmm4, %xmm3
    jne     .Lnonzero
    jp      .Lnonzero
    # largest rate is zero: return DBL_MAX
    movabs  $0x7fefffffffffffff, %rax
    movq    %rax, %xmm0
    ret

.Lnonzero:
    # return cfl / largest rate
    movapd  %xmm1, %xmm0
    divsd   %xmm3, %xmm0
    ret

    .size   spark_cfldt, .-spark_cfldt
    .section .note.GNU-stack,"",@progbits
