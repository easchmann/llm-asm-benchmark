.section .rodata
.align 8
one:          .long 0, 0x3FF00000           # 1.0 as double
abs_mask:     .long 0xFFFFFFFF, 0x7FFFFFFF  # mask for absolute value (sign bit clear)
dbl_max:      .long 0xFFFFFFFF, 0x7FEFFFFF  # DBL_MAX
zero:         .long 0, 0                    # 0.0 as double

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
    movapd  xmm2, xmm0              # xmm2 = dx
    movsd   xmm0, [rip + one]       # xmm0 = 1.0
    divsd   xmm0, xmm2              # xmm0 = 1.0 / dx
    movapd  xmm2, xmm0              # xmm2 = inv

    # maxrate = 0.0
    xorpd   xmm3, xmm3              # xmm3 = maxrate

    # Load absolute value mask
    movapd  xmm4, [rip + abs_mask]  # xmm4 = abs mask

    # Keep cfl in xmm1 (caller-saved, we don't modify it)

.Lloop:
    # Load cell data: dens (offset 0), vx (offset 8), pres (offset 32), gamc (offset 40)
    movsd   xmm0, [rsi + 0*8]       # dens
    movsd   xmm5, [rsi + 1*8]       # vx
    movsd   xmm6, [rsi + 4*8]       # pres
    movsd   xmm7, [rsi + 5*8]       # gamc

    # u = abs(vx)
    andpd   xmm5, xmm4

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

    # After loop: if maxrate != 0.0 return cfl / maxrate else DBL_MAX
    ucomisd xmm3, [rip + zero]
    je      .Lreturn_dbl_max        # maxrate == 0

    # return cfl / maxrate
    movapd  xmm0, xmm1              # xmm0 = cfl
    divsd   xmm0, xmm3              # xmm0 = cfl / maxrate
    ret

.Lreturn_dbl_max:
    movsd   xmm0, [rip + dbl_max]
    ret

.size spark_cfldt, . - spark_cfldt
