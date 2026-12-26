    .text
    .globl spark_cfldt
    .type spark_cfldt, @function

# double spark_cfldt(long n, const double *q, double dx, double cfl)
#   rdi = n
#   rsi = q
#   xmm0 = dx
#   xmm1 = cfl

spark_cfldt:
    # xmm2 = 1/dx
    movsd   .Lone(%rip), %xmm2
    divsd   %xmm0, %xmm2            # xmm2 = 1/dx

    pxor    %xmm3, %xmm3            # xmm3 = max rate = 0
    movsd   .Labsmask(%rip), %xmm7  # mask to clear sign bit

    xorl    %eax, %eax              # i = 0

.Lloop:
    # offsets: 0=rho, 8=vx, 16=vy, 24=vz, 32=p, 40=gamma, 48=eint
    movsd   (%rsi), %xmm4           # rho
    movsd   32(%rsi), %xmm5         # p
    movsd   40(%rsi), %xmm6         # gamma

    mulsd   %xmm6, %xmm5            # gamma*p
    divsd   %xmm4, %xmm5            # gamma*p/rho
    sqrtsd  %xmm5, %xmm5            # cs

    movsd   8(%rsi), %xmm0          # vx
    andpd   %xmm7, %xmm0            # |vx|
    addsd   %xmm5, %xmm0            # |vx| + cs
    mulsd   %xmm2, %xmm0            # * (1/dx)

    maxsd   %xmm0, %xmm3            # running max

    addq    $56, %rsi
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lloop

    # if max rate == 0 -> DBL_MAX
    pxor    %xmm0, %xmm0
    ucomisd %xmm0, %xmm3
    jbe     .Lzero                  # (rate <= 0) -> treat as zero

    movapd  %xmm1, %xmm0
    divsd   %xmm3, %xmm0
    ret

.Lzero:
    movsd   .Ldblmax(%rip), %xmm0
    ret

    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 8
.Lone:
    .quad 0x3ff0000000000000        # 1.0
.Labsmask:
    .quad 0x7fffffffffffffff
.Ldblmax:
    .quad 0x7fefffffffffffff        # DBL_MAX
