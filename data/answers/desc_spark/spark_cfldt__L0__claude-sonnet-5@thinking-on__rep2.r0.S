    .text
    .globl spark_cfldt
    .type spark_cfldt,@function

spark_cfldt:
    # rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl

    movsd   .LC_one(%rip), %xmm2
    divsd   %xmm0, %xmm2          # xmm2 = inv = 1.0 / dx

    xorpd   %xmm3, %xmm3          # xmm3 = maxrate = 0.0

    movapd  .LC_absmask(%rip), %xmm8

    mov     %rsi, %r9             # r9 = pointer to current cell
    xor     %rax, %rax            # i = 0

.Lloop:
    cmp     %rdi, %rax
    jge     .Lloop_end

    movsd   0(%r9), %xmm4         # DENS
    movsd   8(%r9), %xmm5         # VELX
    movsd   32(%r9), %xmm6        # PRES
    movsd   40(%r9), %xmm7        # GAMC

    andpd   %xmm8, %xmm5          # u = fabs(VELX)

    mulsd   %xmm6, %xmm7          # GAMC * PRES
    divsd   %xmm4, %xmm7          # GAMC * PRES / DENS
    sqrtsd  %xmm7, %xmm7          # sqrt(...)

    addsd   %xmm7, %xmm5          # u + sqrt(...)
    mulsd   %xmm2, %xmm5          # rate = (u + sqrt(...)) * inv

    ucomisd %xmm3, %xmm5          # compare rate (xmm5) with maxrate (xmm3)
    jbe     .Lskip                # if rate <= maxrate, skip update

    movsd   %xmm5, %xmm3          # maxrate = rate

.Lskip:
    add     $56, %r9              # advance to next cell (7 doubles = 56 bytes)
    inc     %rax
    jmp     .Lloop

.Lloop_end:
    pxor    %xmm9, %xmm9
    ucomisd %xmm9, %xmm3          # compare maxrate with 0.0
    je      .Lzero

    divsd   %xmm3, %xmm1          # xmm1 = cfl / maxrate
    movsd   %xmm1, %xmm0
    jmp     .Ldone

.Lzero:
    movsd   .LC_dblmax(%rip), %xmm0

.Ldone:
    ret

    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 16
.LC_absmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .align 8
.LC_one:
    .double 1.0

    .align 8
.LC_dblmax:
    .quad 0x7fefffffffffffff
