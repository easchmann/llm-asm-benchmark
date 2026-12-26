# double spark_cfldt(long n, const double *q, double dx, double cfl)
#
# n   -> rdi
# q   -> rsi
# dx  -> xmm0
# cfl -> xmm1
#
# For each cell i: rate_i = (|vx_i| + sqrt(gamma_i * p_i / rho_i)) * (1/dx)
# maxrate = max over i of rate_i
# result = maxrate == 0 ? DBL_MAX : cfl / maxrate

.globl spark_cfldt
.type spark_cfldt,@function

spark_cfldt:
    # Save cfl and dx on stack area (use xmm regs only, no need for stack)
    # Compute inv_dx = 1.0 / dx
    movsd   %xmm0, %xmm2        # xmm2 = dx
    movsd   %xmm1, %xmm3        # xmm3 = cfl, save it

    movsd   .Lone(%rip), %xmm4
    divsd   %xmm2, %xmm4        # xmm4 = 1/dx

    xorpd   %xmm5, %xmm5        # xmm5 = maxrate accumulator = 0.0

    xorq    %rax, %rax          # loop index i = 0

.Lloop:
    cmpq    %rdi, %rax
    jge     .Ldone_loop

    # pointer to cell i: q + 7*i*8 = q + 56*i
    movq    %rax, %rcx
    imulq   $56, %rcx, %rcx
    addq    %rsi, %rcx          # rcx = &q[7*i]

    movsd   0(%rcx), %xmm6      # density
    movsd   8(%rcx), %xmm7      # vx
    movsd   32(%rcx), %xmm8     # pressure
    movsd   40(%rcx), %xmm9     # gamma

    # |vx|
    movsd   .Labsmask(%rip), %xmm10
    andpd   %xmm10, %xmm7       # xmm7 = |vx|

    # sound speed = sqrt(gamma * p / rho)
    mulsd   %xmm8, %xmm9        # xmm9 = gamma * p
    divsd   %xmm6, %xmm9        # xmm9 = gamma*p/rho
    sqrtsd  %xmm9, %xmm9        # xmm9 = sound speed

    addsd   %xmm9, %xmm7        # xmm7 = |vx| + c
    mulsd   %xmm4, %xmm7        # xmm7 = (|vx|+c) * (1/dx)

    maxsd   %xmm7, %xmm5        # xmm5 = max(maxrate, rate)

    incq    %rax
    jmp     .Lloop

.Ldone_loop:
    # if maxrate == 0.0 -> return DBL_MAX
    xorpd   %xmm11, %xmm11
    ucomisd %xmm11, %xmm5
    jne     .Lnonzero
    # could be zero (equal) - also check not NaN (ucomisd handles that via jp, but rates can't be NaN per spec)
    movsd   .Ldblmax(%rip), %xmm0
    ret

.Lnonzero:
    movsd   %xmm3, %xmm0        # cfl
    divsd   %xmm5, %xmm0        # cfl / maxrate
    ret

.section .rodata
.align 16
.Lone:
    .quad 0x3FF0000000000000     # 1.0
.align 16
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
.align 16
.Ldblmax:
    .quad 0x7FEFFFFFFFFFFFFF     # DBL_MAX
