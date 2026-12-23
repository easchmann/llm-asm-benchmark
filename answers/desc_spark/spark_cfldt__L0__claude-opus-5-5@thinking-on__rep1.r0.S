    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function
spark_cfldt:
    # rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
    movsd   .Lone(%rip), %xmm2
    divsd   %xmm0, %xmm2            # xmm2 = inv = 1/dx
    xorpd   %xmm3, %xmm3            # xmm3 = maxrate = 0.0
    movsd   .Labsmask(%rip), %xmm4  # abs mask (low 64 bits)
    testq   %rdi, %rdi
    jle     .Ldone

.Lloop:
    movsd   8(%rsi), %xmm5          # velx
    andpd   %xmm4, %xmm5            # u = |velx|
    movsd   40(%rsi), %xmm6         # gamc
    mulsd   32(%rsi), %xmm6         # gamc * pres
    divsd   0(%rsi), %xmm6          # / dens
    sqrtsd  %xmm6, %xmm6            # sqrt(...)
    addsd   %xmm6, %xmm5            # u + cs
    mulsd   %xmm2, %xmm5            # rate = (u + cs) * inv

    movapd  %xmm5, %xmm6
    mulsd   %xmm1, %xmm6            # rate * cfl
    movapd  %xmm3, %xmm7
    mulsd   %xmm1, %xmm7            # maxrate * cfl
    ucomisd %xmm7, %xmm6
    jbe     .Lskip                  # not (rate*cfl > maxrate*cfl), incl. unordered
    movapd  %xmm5, %xmm3            # maxrate = rate
.Lskip:
    addq    $56, %rsi
    decq    %rdi
    jnz     .Lloop

.Ldone:
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm3
    jp      .Ldiv
    jne     .Ldiv
    movsd   .Ldblmax(%rip), %xmm0
    ret
.Ldiv:
    movapd  %xmm1, %xmm0
    divsd   %xmm3, %xmm0            # cfl / maxrate
    ret
    .size   spark_cfldt, .-spark_cfldt

    .section .rodata
    .align  8
.Lone:
    .double 1.0
.Labsmask:
    .quad   0x7fffffffffffffff
.Ldblmax:
    .quad   0x7fefffffffffffff

    .section .note.GNU-stack,"",@progbits
