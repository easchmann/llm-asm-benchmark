/* call-id: 926380 */
.section .rodata
.align 16
abs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
.align 8
one_const:
    .double 1.0
dbl_max_bits:
    .quad 0x7FEFFFFFFFFFFFFF

.text
.globl spark_cfldt
.type spark_cfldt, @function
spark_cfldt:
    # rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
    movapd  %xmm1, %xmm3        # xmm3 = cfl
    movsd   one_const(%rip), %xmm2
    divsd   %xmm0, %xmm2        # xmm2 = inv = 1.0 / dx
    xorpd   %xmm4, %xmm4        # xmm4 = maxrate = 0.0

    mov     %rdi, %r8           # counter = n
    mov     %rsi, %r9           # pointer = q

.Lloop:
    movsd   8(%r9), %xmm5       # VELX
    movapd  abs_mask(%rip), %xmm10
    andpd   %xmm10, %xmm5       # u = fabs(VELX)

    movsd   40(%r9), %xmm6      # GAMC
    mulsd   32(%r9), %xmm6      # GAMC * PRES
    divsd   0(%r9), %xmm6       # / DENS
    sqrtsd  %xmm6, %xmm6        # sqrt(GAMC*PRES/DENS)
    addsd   %xmm6, %xmm5        # u + sqrt(...)
    mulsd   %xmm2, %xmm5        # rate = (u + sqrt(...)) * inv

    movapd  %xmm5, %xmm7
    mulsd   %xmm3, %xmm7        # rate * cfl
    movapd  %xmm4, %xmm8
    mulsd   %xmm3, %xmm8        # maxrate * cfl

    comisd  %xmm8, %xmm7        # compare (rate*cfl) ? (maxrate*cfl)
    jbe     .Lskip
    movapd  %xmm5, %xmm4        # maxrate = rate
.Lskip:
    add     $56, %r9            # advance by 7 doubles = 56 bytes
    dec     %r8
    jnz     .Lloop

    xorpd   %xmm9, %xmm9
    ucomisd %xmm9, %xmm4        # compare maxrate with 0.0
    je      .Lzero

    movapd  %xmm3, %xmm0
    divsd   %xmm4, %xmm0        # cfl / maxrate
    ret

.Lzero:
    movq    dbl_max_bits(%rip), %xmm0
    ret

.size spark_cfldt, .-spark_cfldt
