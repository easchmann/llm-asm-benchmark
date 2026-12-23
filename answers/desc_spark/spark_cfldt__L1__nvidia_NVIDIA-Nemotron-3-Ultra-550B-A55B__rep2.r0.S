.section .rodata
.align 8
.LC_one:
    .long 0x00000000
    .long 0x3FF00000          # 1.0 as double
.align 8
.LC_abs_mask:
    .long 0xFFFFFFFF
    .long 0x7FFFFFFF          # mask to clear sign bit (fabs)
.align 8
.LC_dbl_max:
    .long 0xFFFFFFFF
    .long 0x7FEFFFFF          # DBL_MAX

.section .text
.globl spark_cfldt
.type spark_cfldt, @function
spark_cfldt:
    # rdi = n (long)
    # rsi = q (const double*)
    # xmm0 = dx (double)
    # xmm1 = cfl (double)
    # Returns double in xmm0

    # Handle n <= 0 (spec says n>=1, but be safe)
    testq   %rdi, %rdi
    jle     .Lreturn_dbl_max

    # inv_dx = 1.0 / dx
    movsd   .LC_one(%rip), %xmm3
    divsd   %xmm0, %xmm3                # xmm3 = 1.0 / dx

    # maxrate = 0.0
    xorpd   %xmm2, %xmm2

    # Loop pointers
    movq    %rsi, %r8                   # r8 = current cell pointer
    movq    %rdi, %rcx                  # rcx = n

.Lloop:
    # Load cell data (7 doubles per cell)
    movsd   (%r8), %xmm4                # rho
    movsd   8(%r8), %xmm5               # u (x-velocity)
    movsd   32(%r8), %xmm6              # p (pressure)
    movsd   40(%r8), %xmm7              # gamma

    # term = gamma * p / rho
    mulsd   %xmm6, %xmm7                # xmm7 = gamma * p
    divsd   %xmm4, %xmm7                # xmm7 = gamma * p / rho

    # sqrt(term)
    sqrtsd  %xmm7, %xmm7

    # abs(u)
    andpd   .LC_abs_mask(%rip), %xmm5

    # rate = (|u| + sqrt_term) * inv_dx
    addsd   %xmm7, %xmm5
    mulsd   %xmm3, %xmm5                # xmm5 = rate

    # maxrate = max(maxrate, rate)
    maxsd   %xmm5, %xmm2

    # Next cell
    addq    $56, %r8                    # 7 * 8 = 56 bytes per cell
    decq    %rcx
    jne     .Lloop

    # If maxrate == 0 return DBL_MAX
    xorpd   %xmm4, %xmm4                # zero
    ucomisd %xmm4, %xmm2
    je      .Lreturn_dbl_max

    # Return cfl / maxrate
    divsd   %xmm2, %xmm1                # xmm1 = cfl / maxrate
    movapd  %xmm1, %xmm0
    ret

.Lreturn_dbl_max:
    movsd   .LC_dbl_max(%rip), %xmm0
    ret

.size spark_cfldt, .-spark_cfldt
