# double spark_cfldt(long n, const double *q, double dx, double cfl)
#   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
#   Returns (xmm0): cfl / maxrate, or DBL_MAX if maxrate == 0
#
# Cell layout (7 doubles, stride 56 bytes):
#   +0  rho, +8 u, +16 v, +24 w, +32 p, +40 gamma, +48 e

    .text
    .p2align 4
    .globl  spark_cfldt
    .type   spark_cfldt, @function
spark_cfldt:
    movapd  %xmm1, %xmm7          # save cfl
    xorpd   %xmm4, %xmm4          # maxrate = 0.0
    imulq   $56, %rdi, %rdx
    addq    %rsi, %rdx            # rdx = end pointer (q + 7*n doubles)
    cmpq    %rdx, %rsi
    je      .Lfinish              # empty range guard

    movsd   .Lone(%rip), %xmm5
    divsd   %xmm0, %xmm5          # xmm5 = 1/dx
    movapd  .Labsmask(%rip), %xmm6

    .p2align 4
.Lloop:
    movsd   0(%rsi), %xmm0        # rho
    movsd   8(%rsi), %xmm1        # u
    movsd   32(%rsi), %xmm2       # p
    mulsd   40(%rsi), %xmm2       # gamma * p
    divsd   %xmm0, %xmm2          # gamma * p / rho
    sqrtsd  %xmm2, %xmm2          # sound speed
    andpd   %xmm6, %xmm1          # |u|
    addsd   %xmm2, %xmm1          # |u| + c
    mulsd   %xmm5, %xmm1          # rate = (|u| + c) * (1/dx)
    maxsd   %xmm1, %xmm4          # maxrate = max(maxrate, rate)
    addq    $56, %rsi
    cmpq    %rdx, %rsi
    jne     .Lloop

.Lfinish:
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm4          # maxrate == 0 ?
    je      .Lzero
    movapd  %xmm7, %xmm0          # cfl
    divsd   %xmm4, %xmm0          # cfl / maxrate
    ret
.Lzero:
    movsd   .Ldblmax(%rip), %xmm0
    ret
    .size   spark_cfldt, .-spark_cfldt

    .section .rodata
    .p2align 4
.Labsmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
    .p2align 3
.Lone:
    .double 1.0
.Ldblmax:
    .quad   0x7fefffffffffffff    # DBL_MAX

    .section .note.GNU-stack,"",@progbits
