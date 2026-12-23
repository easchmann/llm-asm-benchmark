# double spark_cfldt(long n, const double *q, double dx, double cfl)
#
# n   in rdi
# q   in rsi
# dx  in xmm0
# cfl in xmm1
#
# For each cell i, rate_i = (fabs(vx_i) + sqrt(gamma_i * p_i / rho_i)) / dx
# maxrate = max over i of rate_i
# result = cfl / maxrate, or DBL_MAX if maxrate equals zero

.globl spark_cfldt
.type spark_cfldt,@function

spark_cfldt:
    movsd   %xmm0, %xmm2        # xmm2 = dx
    movsd   %xmm1, %xmm3        # xmm3 = cfl, save it

    movsd   .Lone(%rip), %xmm4
    divsd   %xmm2, %xmm4        # xmm4 = 1/dx

    xorpd   %xmm5, %xmm5        # xmm5 = maxrate accumulator = 0.0

    xorq    %rax, %rax          # loop index i = 0

.Lloop:
    cmpq    %rdi, %rax
    jge     .Ldone_loop

    movq    %rax, %rcx
    imulq   $56, %rcx, %rcx
    addq    %rsi, %rcx          # rcx points to cell i

    movsd   0(%rcx), %xmm6      # density
    movsd   8(%rcx), %xmm7      # vx
    movsd   32(%rcx), %xmm8     # pressure
    movsd   40(%rcx), %xmm9     # gamma

    movsd   .Labsmask(%rip), %xmm10
    andpd   %xmm10, %xmm7       # xmm7 = fabs(vx)

    mulsd   %xmm8, %xmm9        # xmm9 = gamma * p
    divsd   %xmm6, %xmm9        # xmm9 = gamma*p/rho
    sqrtsd  %xmm9, %xmm9        # xmm9 = sound speed

    addsd   %xmm9, %xmm7        # xmm7 = fabs(vx) + c
    mulsd   %xmm4, %xmm7        # xmm7 = (fabs(vx)+c) * (1/dx)

    maxsd   %xmm7, %xmm5        # xmm5 = max(maxrate, rate)

    incq    %rax
    jmp     .Lloop

.Ldone_loop:
    xorpd   %xmm11, %xmm11
    ucomisd %xmm11, %xmm5
    jne     .Lnonzero
    movsd   .Ldblmax(%rip), %xmm0
    ret

.Lnonzero:
    movsd   %xmm3, %xmm0        # cfl
    divsd   %xmm5, %xmm0        # cfl / maxrate
    ret

.section .rodata
.align 16
.Lone:
    .quad 0x3FF0000000000000
.align 16
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
.align 16
.Ldblmax:
    .quad 0x7FEFFFFFFFFFFFFF
