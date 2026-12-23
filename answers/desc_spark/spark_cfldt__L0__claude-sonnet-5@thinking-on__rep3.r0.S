.section .rodata
.align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x0000000000000000

.align 8
.LC1:
    .quad 0x3ff0000000000000      # 1.0

.Ldblmax:
    .quad 0x7fefffffffffffff      # DBL_MAX

.section .text
.globl spark_cfldt
.type spark_cfldt, @function
spark_cfldt:
    # rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
    xorpd   %xmm2, %xmm2        # maxrate = 0.0
    movsd   .LC1(%rip), %xmm3
    divsd   %xmm0, %xmm3        # xmm3 = inv = 1.0 / dx

    mov     %rsi, %rcx          # rcx = c pointer, starts at q
    xor     %rax, %rax          # i = 0

    test    %rdi, %rdi
    jle     .Ldone

.Lloop:
    movsd   8(%rcx), %xmm5      # VELX
    andpd   .Labsmask(%rip), %xmm5   # u = fabs(VELX)

    movsd   40(%rcx), %xmm6     # GAMC
    mulsd   32(%rcx), %xmm6     # GAMC * PRES
    divsd   (%rcx), %xmm6       # (GAMC*PRES) / DENS
    sqrtsd  %xmm6, %xmm6        # sqrt(...)

    addsd   %xmm6, %xmm5        # u + sqrt(...)
    mulsd   %xmm3, %xmm5        # rate = (u + sqrt(...)) * inv

    ucomisd %xmm2, %xmm5        # compare rate vs maxrate
    jbe     .Lskip
    movsd   %xmm5, %xmm2        # maxrate = rate
.Lskip:
    add     $56, %rcx           # advance to next cell (7*8 bytes)
    inc     %rax
    cmp     %rdi, %rax
    jl      .Lloop

.Ldone:
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm2
    je      .Lzero

    divsd   %xmm2, %xmm1        # cfl / maxrate
    movapd  %xmm1, %xmm0
    ret

.Lzero:
    movsd   .Ldblmax(%rip), %xmm0
    ret

.size spark_cfldt, .-spark_cfldt
