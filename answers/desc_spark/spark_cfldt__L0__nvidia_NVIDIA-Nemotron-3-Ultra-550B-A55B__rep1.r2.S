.code64
.section .rodata
.align 16
CONST_ONE:        .double 1.0
CONST_ABS_MASK:   .quad   0x7FFFFFFFFFFFFFFF
CONST_DBL_MAX:    .quad   0x7FEFFFFFFFFFFFFF
CONST_ZERO:       .double 0.0

.section .text
.globl spark_cfldt
.type spark_cfldt, @function
spark_cfldt:
    # rdi = n (long)
    # rsi = q (const double*)
    # xmm0 = dx (double)
    # xmm1 = cfl (double)
    # Return value in xmm0

    mov     rcx, rdi                # rcx = n
    test    rcx, rcx
    jz      .Lreturn_dbl_max        # n >= 1 per spec, but be safe

    # Compute inv = 1.0 / dx
    movsd   xmm2, CONST_ONE(%rip)   # xmm2 = 1.0
    divsd   xmm2, xmm0              # xmm2 = 1.0 / dx (inv)
    # xmm0 (dx) is now free for reuse

    # maxrate = 0.0
    xorpd   xmm3, xmm3              # xmm3 = maxrate (all 128 bits zero)

    # Load absolute value mask (sign bit clear)
    movq    xmm4, CONST_ABS_MASK(%rip)  # xmm4[63:0] = mask, xmm4[127:64] = 0

    # cfl remains in xmm1 (caller-saved, we don't modify it)

.Lloop:
    # Load cell data: dens (offset 0), vx (offset 8), pres (offset 32), gamc (offset 40)
    movsd   xmm0, (rsi)             # dens
    movsd   xmm5, 8(rsi)            # vx
    movsd   xmm6, 32(rsi)           # pres
    movsd   xmm7, 40(rsi)           # gamc

    # u = abs(vx)
    andpd   xmm5, xmm4              # clear sign bit of vx (low 64), high 64 zeroed

    # temp = gamc * pres / dens
    mulsd   xmm7, xmm6              # gamc * pres
    divsd   xmm7, xmm0              # / dens

    # sqrt_temp = sqrt(temp)
    sqrtsd  xmm7, xmm7

    # rate = (u + sqrt_temp) * inv
    addsd   xmm5, xmm7
    mulsd   xmm5, xmm2

    # maxrate = max(maxrate, rate)
    maxsd   xmm3, xmm5

    add     rsi, 56                 # advance to next cell (7 doubles * 8 bytes)
    dec     rcx
    jnz     .Lloop

    # After loop: if maxrate == 0.0 return DBL_MAX else return cfl / maxrate
    ucomisd xmm3, CONST_ZERO(%rip)
    je      .Lreturn_dbl_max        # maxrate == 0 (or NaN, but inputs valid)

    # return cfl / maxrate
    movapd  xmm0, xmm1              # xmm0 = cfl
    divsd   xmm0, xmm3              # xmm0 = cfl / maxrate
    ret

.Lreturn_dbl_max:
    movsd   xmm0, CONST_DBL_MAX(%rip)
    ret

.size spark_cfldt, . - spark_cfldt
