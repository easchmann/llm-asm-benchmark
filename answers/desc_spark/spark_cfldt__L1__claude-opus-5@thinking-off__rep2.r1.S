    .text
    .globl spark_cfldt
    .type spark_cfldt, @function

spark_cfldt:
    // %rdi = n, %rsi = q, %xmm0 = dx, %xmm1 = cfl
    // invdx = 1.0 / dx
    movsd       .LC_one(%rip), %xmm2
    divsd       %xmm0, %xmm2            // %xmm2 = 1/dx
    xorpd       %xmm3, %xmm3            // %xmm3 = maxrate = 0
    movsd       .LC_absmask(%rip), %xmm4

.Lloop:
    movsd       0(%rsi), %xmm5          // rho
    movsd       8(%rsi), %xmm6          // u
    movsd       32(%rsi), %xmm7         // p
    mulsd       40(%rsi), %xmm7         // gamma * p
    divsd       %xmm5, %xmm7            // gamma*p/rho
    sqrtsd      %xmm7, %xmm7            // sound speed
    andpd       %xmm4, %xmm6            // |u|
    addsd       %xmm7, %xmm6            // |u| + c
    mulsd       %xmm2, %xmm6            // rate = (|u|+c)/dx
    maxsd       %xmm6, %xmm3            // maxrate = max(maxrate, rate)

    addq        $56, %rsi
    decq        %rdi
    jnz         .Lloop

    // if maxrate != 0 return cfl / maxrate, else return DBL_MAX
    xorpd       %xmm0, %xmm0
    ucomisd     %xmm0, %xmm3
    jp          .Ldivide                // NaN: treat as nonzero, divide
    je          .Lzero

.Ldivide:
    divsd       %xmm3, %xmm1
    movapd      %xmm1, %xmm0
    ret

.Lzero:
    movsd       .LC_dblmax(%rip), %xmm0
    ret

    .size spark_cfldt, .-spark_cfldt

    .section    .rodata
    .align 8
.LC_one:
    .quad       0x3ff0000000000000      // 1.0
.LC_absmask:
    .quad       0x7fffffffffffffff
.LC_dblmax:
    .quad       0x7fefffffffffffff      // DBL_MAX

    .section    .note.GNU-stack,"",@progbits
