.section .text
.globl spark_cfldt
.type spark_cfldt, @function
.p2align 4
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
    movq    $0x3FF0000000000000, %rax     # 1.0 as double
    movq    %rax, %xmm3
    divsd   %xmm0, %xmm3                  # xmm3 = 1.0 / dx

    # abs mask for fabs
    movq    $0x7FFFFFFFFFFFFFFF, %rax     # sign bit mask
    movq    %rax, %xmm4                   # xmm4 = abs_mask (low 64 bits)

    # maxrate = 0.0
    xorpd   %xmm2, %xmm2

    # Loop pointers
    movq    %rsi, %r8                     # r8 = current cell pointer
    movq    %rdi, %rcx                    # rcx = n

.Lloop:
    # Load cell data (7 doubles per cell)
    # Offsets: 0=rho, 8=u, 16=v, 24=w, 32=p, 40=gamma, 48=energy
    movsd   (%r8), %xmm0                  # rho (xmm0 free after divsd)
    movsd   8(%r8), %xmm5                 # u (x-velocity)
    movsd   32(%r8), %xmm6                # p (pressure)
    movsd   40(%r8), %xmm7                # gamma

    # term = gamma * p / rho
    mulsd   %xmm6, %xmm7                  # xmm7 = gamma * p
    divsd   %xmm0, %xmm7                  # xmm7 = gamma * p / rho

    # sqrt(term)
    sqrtsd  %xmm7, %xmm7

    # abs(u)
    andpd   %xmm4, %xmm5                  # xmm5 = |u|

    # rate = (|u| + sqrt_term) * inv_dx
    addsd   %xmm7, %xmm5
    mulsd   %xmm3, %xmm5                  # xmm5 = rate

    # maxrate = max(maxrate, rate)
    maxsd   %xmm5, %xmm2

    # Next cell
    addq    $56, %r8                      # 7 * 8 = 56 bytes per cell
    decq    %rcx
    jne     .Lloop

    # If maxrate == 0 return DBL_MAX
    xorpd   %xmm0, %xmm0                  # zero
    ucomisd %xmm0, %xmm2
    je      .Lreturn_dbl_max

    # Return cfl / maxrate
    divsd   %xmm2, %xmm1                  # xmm1 = cfl / maxrate
    movsd   %xmm1, %xmm0
    ret

.Lreturn_dbl_max:
    movq    $0x7FEFFFFFFFFFFFFF, %rax     # DBL_MAX
    movq    %rax, %xmm0
    ret

.size spark_cfldt, .-spark_cfldt
