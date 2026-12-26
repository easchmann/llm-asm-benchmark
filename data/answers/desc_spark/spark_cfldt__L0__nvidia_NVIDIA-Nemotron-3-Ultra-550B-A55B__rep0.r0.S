.section .rodata
.LC1:
    .double 1.0
.LCabs:
    .quad 0x7FFFFFFFFFFFFFFF
.LCdblmax:
    .double 1.7976931348623157e+308

.section .text
.globl spark_cfldt
.type spark_cfldt, @function
spark_cfldt:
    # Save cfl (xmm1) to xmm8
    movapd  %xmm1, %xmm8

    # Compute inv = 1.0 / dx
    movsd   .LC1(%rip), %xmm2
    divsd   %xmm0, %xmm2

    # Initialize maxrate = 0.0
    xorpd   %xmm3, %xmm3

    # Load absolute value mask (clear sign bit)
    movq    .LCabs(%rip), %xmm4

    # Load DBL_MAX
    movsd   .LCdblmax(%rip), %xmm5

    # Loop setup: n in rcx, cell pointer in r8
    movq    %rdi, %rcx
    movq    %rsi, %r8
    testq   %rcx, %rcx
    jle     .Lcheck_maxrate

.Lloop:
    # Load cell fields
    movsd   (%r8), %xmm0        # dens (index 0)
    movsd   8(%r8), %xmm1       # velx (index 1)
    movsd   32(%r8), %xmm6      # pres (index 4)
    movsd   40(%r8), %xmm7      # gamc (index 5)

    # u = |velx|
    andpd   %xmm4, %xmm1

    # temp = gamc * pres / dens
    mulsd   %xmm6, %xmm7
    divsd   %xmm0, %xmm7

    # sqrt(temp)
    sqrtsd  %xmm7, %xmm7

    # rate = (u + sqrt) * inv
    addsd   %xmm1, %xmm7
    mulsd   %xmm2, %xmm7

    # maxrate = max(maxrate, rate)
    maxsd   %xmm3, %xmm7
    movapd  %xmm7, %xmm3

    # Next cell
    addq    $56, %r8
    decq    %rcx
    jne     .Lloop

.Lcheck_maxrate:
    # If maxrate == 0.0 return DBL_MAX else return cfl / maxrate
    xorpd   %xmm0, %xmm0
    ucomisd %xmm3, %xmm0
    je      .Lreturn_dblmax

    divsd   %xmm3, %xmm8
    movapd  %xmm8, %xmm0
    ret

.Lreturn_dblmax:
    movapd  %xmm5, %xmm0
    ret

.size spark_cfldt, .-spark_cfldt
