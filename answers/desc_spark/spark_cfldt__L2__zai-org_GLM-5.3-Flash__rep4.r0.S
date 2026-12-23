# spark_cfldt.S
#
# double spark_cfldt(long n, const double *q, double dx, double cfl)
#
# q holds n cells, 7 doubles per cell (density, u, v, w, pressure, gamma,
# internal energy per unit volume) stored consecutively.
#
# For each cell:  a^2 = gamma*p/rho,  s = |u| + sqrt(a^2),  R = s * (1/dx)
# R* = max(0, max_i R_i)
# result = cfl / R*  if R* != 0, else DBL_MAX.
#
# GNU assembler, AT&T syntax, x86-64 System V. Leaf function, no calls.
# Uses only SSE2 scalar double instructions.

    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function

spark_cfldt:
    # rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
    movq    %xmm1, %r8              # stash cfl (bit pattern) in a GPR

    movsd   .Lone(%rip), %xmm5
    divsd   %xmm0, %xmm5            # xmm5 = lambda = 1.0 / dx

    pxor    %xmm4, %xmm4            # xmm4 = R* = +0.0

    movq    %rdi, %rcx              # loop counter
    testq   %rcx, %rcx
    je      .Ldone

.Lloop:
    movsd   0(%rsi),  %xmm0         # rho
    movsd   8(%rsi),  %xmm1         # u (x-velocity)
    movsd   32(%rsi), %xmm2         # p
    movsd   40(%rsi), %xmm3         # gamma

    andpd   .Labsmask(%rip), %xmm1  # |u|
    mulsd   %xmm3, %xmm2            # gamma * p
    divsd   %xmm0, %xmm2            # a^2 = gamma*p / rho
    sqrtsd  %xmm2, %xmm2            # sqrt(a^2) = a
    addsd   %xmm1, %xmm2            # s = |u| + a
    mulsd   %xmm5, %xmm2            # R = s * lambda

    maxsd   %xmm2, %xmm4            # R* = max(R*, R)   (all values >= 0)

    addq    $56, %rsi               # advance 7 doubles
    subq    $1, %rcx
    jne     .Lloop

.Ldone:
    pxor    %xmm6, %xmm6
    ucomisd %xmm4, %xmm6            # compare R* against 0.0
    jne     .Lnonzero               # R* != 0 -> normal path

    # R* == 0 -> DBL_MAX
    movsd   .Ldblmax(%rip), %xmm0
    ret

.Lnonzero:
    movq    %r8, %xmm1              # cfl
    movapd  %xmm1, %xmm0
    divsd   %xmm4, %xmm0            # result = cfl / R*
    ret

    .size   spark_cfldt, . - spark_cfldt

    .section .rodata
    .align  16
.Labsmask:                          # mask to clear the sign bit of a double
    .quad   0x7FFFFFFFFFFFFFFF
    .quad   0x7FFFFFFFFFFFFFFF
.Lone:                              # 1.0
    .quad   0x3FF0000000000000
.Ldblmax:                           # DBL_MAX = largest finite double
    .quad   0x7FEFFFFFFFFFFFFF
