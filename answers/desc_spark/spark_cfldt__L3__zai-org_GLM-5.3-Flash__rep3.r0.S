# double spark_cfldt(long n, const double *q, double dx, double cfl)
# q[7*i+0] = rho, q[7*i+1] = u, q[7*i+4] = p, q[7*i+5] = gamma
# rate_i = (|u| + sqrt(gamma*p/rho)) / dx
# return cfl / max(rate_i), or DBL_MAX if max rate is zero.

    .text
    .globl spark_cfldt
    .type  spark_cfldt, @function

spark_cfldt:
    # rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
    mov     %rsi, %r9           # r9 = q pointer
    mov     %rdi, %r8           # r8 = loop counter (n)

    # xmm4 = 1/dx
    movsd   const_one(%rip), %xmm4
    divsd   %xmm0, %xmm4        # 1.0 / dx

    # xmm7 = absolute-value mask
    movq    abs_mask(%rip), %xmm7

    # xmm2 = max rate accumulator, start at +0.0
    xorpd   %xmm2, %xmm2

.Lloop:
    # sound speed = sqrt(gamma * p / rho)
    movsd   40(%r9), %xmm0      # gamma
    mulsd   32(%r9), %xmm0      # gamma * p
    divsd   0(%r9), %xmm0       # gamma * p / rho
    sqrtsd  %xmm0, %xmm0        # sqrt(...)

    # |u|
    movsd   8(%r9), %xmm3       # u
    andpd   %xmm7, %xmm3        # |u|

    addsd   %xmm3, %xmm0        # |u| + cs
    mulsd   %xmm4, %xmm0        # * (1/dx)

    maxsd   %xmm0, %xmm2        # track maximum rate

    add     $56, %r9            # advance to next cell (7 doubles)
    dec     %r8
    jne     .Lloop

    # if max rate == 0 -> DBL_MAX
    movq    %xmm2, %rax
    test    %rax, %rax
    jz      .Lzero

    # result = cfl / maxrate
    movsd   %xmm1, %xmm0
    divsd   %xmm2, %xmm0
    ret

.Lzero:
    movsd   dbl_max(%rip), %xmm0
    ret

.Lend:
    .size spark_cfldt, .Lend - spark_cfldt

    .section .rodata
    .align 16
const_one:
    .quad   0x3ff0000000000000      # 1.0
    .align  16
abs_mask:
    .quad   0x7fffffffffffffff      # |x| mask (must be sign bit only)
    .quad   0x0000000000000000      # pad second lane to keep alignment
    .align 16
dbl_max:
    .quad   0x7fefffffffffffff      # DBL_MAX
