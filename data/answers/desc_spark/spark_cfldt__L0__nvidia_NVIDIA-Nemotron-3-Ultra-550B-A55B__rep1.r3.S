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
    # %rdi = n (long)
    # %rsi = q (const double*)
    # %xmm0 = dx (double)
    # %xmm1 = cfl (double)
    # Return value in %xmm0

    movq    %rdi, %rcx                # %rcx = n
    testq   %rcx, %rcx
    jz      .Lreturn_dbl_max          # n >= 1 per spec, but be safe

    # Compute inv = 1.0 / dx
    movsd   CONST_ONE(%rip), %xmm2    # %xmm2 = 1.0
    divsd   %xmm0, %xmm2              # %xmm2 = 1.0 / dx (inv)
    # %xmm0 (dx) is now free for reuse

    # maxrate = 0.0
    xorpd   %xmm3, %xmm3              # %xmm3 = maxrate (all 128 bits zero)

    # Load absolute value mask (sign bit clear)
    movq    CONST_ABS_MASK(%rip), %xmm4  # %xmm4[63:0] = mask, %xmm4[127:64] = 0

    # cfl remains in %xmm1 (caller-saved, we don't modify it)

.Lloop:
    # Load cell data: dens (offset 0), vx (offset 8), pres (offset 32), gamc (offset 40)
    movsd   (%rsi), %xmm0             # dens
    movsd   8(%rsi), %xmm5            # vx
    movsd   32(%rsi), %xmm6           # pres
    movsd   40(%rsi), %xmm7           # gamc

    # u = abs(vx)
    andpd   %xmm4, %xmm5              # clear sign bit of vx (low 64), high 64 zeroed

    # temp = gamc * pres / dens
    mulsd   %xmm6, %xmm7              # gamc * pres
    divsd   %xmm0, %xmm7              # / dens

    # sqrt_temp = sqrt(temp)
    sqrtsd  %xmm7, %xmm7

    # rate = (u + sqrt_temp) * inv
    addsd   %xmm7, %xmm5
    mulsd   %xmm2, %xmm5

    # maxrate = max(maxrate, rate)
    maxsd   %xmm5, %xmm3

    addq    $56, %rsi                 # advance to next cell (7 doubles * 8 bytes)
    decq    %rcx
    jnz     .Lloop

    # After loop: if maxrate == 0.0 return DBL_MAX else return cfl / maxrate
    ucomisd CONST_ZERO(%rip), %xmm3
    je      .Lreturn_dbl_max          # maxrate == 0 (or NaN, but inputs valid)

    # return cfl / maxrate
    movapd  %xmm1, %xmm0              # %xmm0 = cfl
    divsd   %xmm3, %xmm0              # %xmm0 = cfl / maxrate
    ret

.Lreturn_dbl_max:
    movsd   CONST_DBL_MAX(%rip), %xmm0
    ret

.size spark_cfldt, . - spark_cfldt
