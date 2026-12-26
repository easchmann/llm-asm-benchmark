    .section .rodata
    .align 16
.LC_one:
    .quad 0x3ff0000000000000
    .quad 0x0000000000000000
.LC_absmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.LC_dblmax:
    .quad 0x7fefffffffffffff
    .quad 0x0000000000000000

    .text
    .globl spark_cfldt
    .type spark_cfldt,@function
spark_cfldt:
    # rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl

    movsd   .LC_one(%rip), %xmm2
    divsd   %xmm0, %xmm2        # xmm2 = inv = 1.0 / dx

    xorpd   %xmm3, %xmm3        # xmm3 = maxrate = 0.0

    mov     %rdi, %rcx          # loop counter = n
    xor     %rax, %rax          # byte offset into q

.Lloop:
    movsd   (%rsi,%rax), %xmm4      # DENS
    movsd   8(%rsi,%rax), %xmm5     # VELX
    movsd   32(%rsi,%rax), %xmm6    # PRES
    movsd   40(%rsi,%rax), %xmm7    # GAMC

    andpd   .LC_absmask(%rip), %xmm5   # u = fabs(VELX)

    mulsd   %xmm6, %xmm7            # xmm7 = GAMC * PRES
    divsd   %xmm4, %xmm7            # xmm7 = GAMC * PRES / DENS
    sqrtsd  %xmm7, %xmm7            # xmm7 = sqrt(GAMC*PRES/DENS)
    addsd   %xmm5, %xmm7            # xmm7 = u + sqrt(...)
    mulsd   %xmm2, %xmm7            # xmm7 = rate = (u + sqrt(...)) * inv

    maxsd   %xmm7, %xmm3            # maxrate = max(maxrate, rate)

    add     $56, %rax               # advance by 7 doubles (56 bytes)
    dec     %rcx
    jnz     .Lloop

    xorpd   %xmm4, %xmm4
    ucomisd %xmm4, %xmm3
    je      .Lzero

    divsd   %xmm3, %xmm1            # xmm1 = cfl / maxrate
    movsd   %xmm1, %xmm0
    ret

.Lzero:
    movsd   .LC_dblmax(%rip), %xmm0
    ret

    .size spark_cfldt, .-spark_cfldt
