# double spark_cfldt(long n, const double *q, double dx, double cfl)
#   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
# Cell layout (7 doubles = 56 bytes): rho, vx, vy, vz, p, gamma, eint

    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function
spark_cfldt:
    movsd   .LC_one(%rip), %xmm2
    divsd   %xmm0, %xmm2              # xmm2 = 1.0 / dx
    xorpd   %xmm3, %xmm3              # maxrate = 0.0
    movsd   .LC_abs(%rip), %xmm4      # mask 0x7fffffffffffffff for |vx|
    imulq   $56, %rdi, %rcx           # bytes occupied by n cells
    addq    %rsi, %rcx                # rcx = end pointer
    cmpq    %rcx, %rsi
    jae     .Ldone                    # n >= 1 per spec, but guard anyway
.Lloop:
    movsd   8(%rsi), %xmm5            # vx
    andpd   %xmm4, %xmm5              # |vx|
    movsd   40(%rsi), %xmm6           # gamma
    mulsd   32(%rsi), %xmm6           # gamma * pressure
    divsd   0(%rsi), %xmm6            # gamma * pressure / density
    sqrtsd  %xmm6, %xmm6              # sound speed
    addsd   %xmm6, %xmm5              # |vx| + cs
    mulsd   %xmm2, %xmm5              # rate = (|vx| + cs) * (1/dx)
    maxsd   %xmm5, %xmm3              # maxrate = max(maxrate, rate)
    addq    $56, %rsi
    cmpq    %rcx, %rsi
    jb      .Lloop
.Ldone:
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm3              # maxrate == 0.0 ?
    je      .Lret_max
    movsd   %xmm1, %xmm0              # cfl
    divsd   %xmm3, %xmm0              # return cfl / maxrate
    ret
.Lret_max:
    movsd   .LC_dblmax(%rip), %xmm0   # return DBL_MAX
    ret
    .size   spark_cfldt, .-spark_cfldt

    .section .rodata
    .p2align 3
.LC_one:
    .double 1.0
.LC_dblmax:
    .quad   0x7fefffffffffffff        # DBL_MAX
.LC_abs:
    .quad   0x7fffffffffffffff        # sign-bit clear mask
