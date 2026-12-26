    .text
    .globl spark_cfldt
    .type spark_cfldt,@function

spark_cfldt:
    # args: rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
    movsd   .LC1(%rip), %xmm4      # xmm4 = 1.0
    divsd   %xmm0, %xmm4           # xmm4 = 1.0 / dx = inv

    xorpd   %xmm3, %xmm3           # maxrate = 0.0

    mov     %rsi, %rax             # pointer to current cell
    mov     %rdi, %rcx             # loop counter

    test    %rcx, %rcx
    jle     .Ldone

.Lloop:
    movsd   8(%rax), %xmm5         # VELX
    andpd   .LCabs(%rip), %xmm5    # u = fabs(VELX)

    movsd   (%rax), %xmm6          # DENS
    movsd   32(%rax), %xmm7        # PRES
    mulsd   40(%rax), %xmm7        # PRES * GAMC
    divsd   %xmm6, %xmm7           # (PRES*GAMC) / DENS
    sqrtsd  %xmm7, %xmm7           # sqrt(...)

    addsd   %xmm7, %xmm5           # u + sqrt(...)
    mulsd   %xmm4, %xmm5           # rate = (u + sqrt(...)) * inv

    comisd  %xmm3, %xmm5           # compare rate vs maxrate
    jbe     .Lskip
    movsd   %xmm5, %xmm3           # maxrate = rate
.Lskip:
    add     $56, %rax              # advance by 7 doubles (7*8 bytes)
    dec     %rcx
    jnz     .Lloop

.Ldone:
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm3           # compare maxrate vs 0.0
    je      .Lzero

    movsd   %xmm1, %xmm0           # cfl
    divsd   %xmm3, %xmm0           # cfl / maxrate
    ret

.Lzero:
    movsd   .LCdblmax(%rip), %xmm0
    ret

    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 16
.LCabs:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
.LC1:
    .double 1.0
.LCdblmax:
    .quad 0x7fefffffffffffff
