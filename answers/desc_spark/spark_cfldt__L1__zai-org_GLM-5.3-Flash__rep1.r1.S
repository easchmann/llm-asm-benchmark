# double spark_cfldt(long n, const double *q, double dx, double cfl)
# GNU assembler, AT&T syntax, System V AMD64 ABI.
#   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl, return in xmm0.

    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function
spark_cfldt:
    # Save inputs
    movq    %rsi, %rdx              # rdx = q (cell pointer)
    movq    %rdi, %rcx              # rcx = loop counter (n)
    movapd  %xmm1, %xmm7            # xmm7 = cfl
    movsd   %xmm0, %xmm6            # xmm6 = dx

    # inv_dx = 1.0 / dx
    movsd   .LC_one(%rip), %xmm1
    divsd   %xmm6, %xmm1            # xmm1 = 1/dx

    # maxrate = 0.0
    xorpd   %xmm0, %xmm0

.Lloop:
    # rate = (|u| + sqrt(gamma * p / rho)) / dx
    movsd   8(%rdx), %xmm2          # u (x-velocity)
    andpd   .LC_abs(%rip), %xmm2    # |u|
    movsd   32(%rdx), %xmm3         # p (pressure)
    movsd   40(%rdx), %xmm4         # gamma
    mulsd   %xmm4, %xmm3            # p * gamma
    movsd   0(%rdx), %xmm5          # rho (density)
    divsd   %xmm5, %xmm3            # gamma * p / rho
    sqrtsd  %xmm3, %xmm3            # sqrt(gamma * p / rho)
    addsd   %xmm3, %xmm2            # |u| + c_s
    mulsd   %xmm1, %xmm2            # rate = (...) * (1/dx)

    # keep the larger of maxrate and rate in xmm0
    maxsd   %xmm2, %xmm0            # xmm0 = max(maxrate, rate)

    addq    $56, %rdx               # advance to next cell (7 doubles)
    decq    %rcx
    jne     .Lloop

    # when maxrate is nonzero, return cfl / maxrate, else DBL_MAX
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0            # compare maxrate with 0.0
    jne     .Lnonzero               # ZF=0 -> maxrate != 0
.Lzero:
    movsd   .LC_dblmax(%rip), %xmm0 # DBL_MAX
    ret
.Lnonzero:
    divsd   %xmm0, %xmm7            # xmm7 = cfl / maxrate
    movapd  %xmm7, %xmm0
    ret
.Lend:
    .size   spark_cfldt, .Lend - spark_cfldt

    .section .rodata.cst16,"aM",@progbits,16
    .align 16
.LC_abs:
    .quad   0x7fffffffffffffff      # mask to clear sign bit of a double
    .quad   0
.LC_one:
    .quad   0x3ff0000000000000      # 1.0
.LC_dblmax:
    .quad   0x7fefffffffffffff      # DBL_MAX
