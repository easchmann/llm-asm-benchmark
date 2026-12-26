# double spark_cfldt(long n, const double *q, double dx, double cfl)
#   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl; returns in xmm0.
#
# Per cell: s = |u| + sqrt(gamma * p / rho). The maximum of s/dx equals
# (max s)/dx because division by the positive dx is monotone, so we track
# the maximum of s and divide once at the end.
# Result: cfl / rate, or DBL_MAX if rate == 0.

    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function

spark_cfldt:
    pxor     %xmm2, %xmm2              # xmm2 = running max of s (starts at 0.0)
    pcmpeqd  %xmm7, %xmm7              # xmm7 = all ones
    psrlq    $1, %xmm7                 # xmm7 = 0x7fffffffffffffff (abs mask)

    movq     %rdi, %rcx                # rcx = cell counter
    movq     %rsi, %rdx                # rdx = pointer to current cell
    testq    %rcx, %rcx
    jz       .Lfinish                  # n == 0: no cells, max stays 0

.Lloop:
    movsd    0(%rdx), %xmm3            # rho   (variable 0)
    movsd    8(%rdx), %xmm4            # u     (variable 1)
    movsd    32(%rdx), %xmm5           # p     (variable 4)
    movsd    40(%rdx), %xmm6           # gamma (variable 5)

    mulsd    %xmm6, %xmm5              # gamma * p
    divsd    %xmm3, %xmm5              # gamma * p / rho
    sqrtsd   %xmm5, %xmm5              # sound speed c

    andpd    %xmm7, %xmm4              # |u|
    addsd    %xmm5, %xmm4              # |u| + c
    maxsd    %xmm4, %xmm2              # xmm2 = max(xmm2, |u| + c)

    addq     $56, %rdx                 # advance by 7 doubles
    decq     %rcx
    jnz      .Lloop

.Lfinish:
    divsd    %xmm0, %xmm2              # rate = max(s) / dx
    xorpd    %xmm3, %xmm3              # xmm3 = 0.0
    ucomisd  %xmm3, %xmm2
    je       .Lzero                    # rate == 0 -> DBL_MAX

    divsd    %xmm2, %xmm1              # cfl / rate
    movapd   %xmm1, %xmm0
    ret

.Lzero:
    movabsq  $0x7fefffffffffffff, %rax # DBL_MAX
    movq     %rax, %xmm0
    ret

    .size   spark_cfldt, .-spark_cfldt

    .section .note.GNU-stack,"",@progbits
