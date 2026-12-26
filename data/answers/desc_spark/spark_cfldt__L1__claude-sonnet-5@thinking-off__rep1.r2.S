# double spark_cfldt(long n, const double *q, double dx, double cfl)
#
# n     -> rdi
# q     -> rsi
# dx    -> xmm0
# cfl   -> xmm1
#
# Layout per cell (7 doubles): rho, u, v, w, p, gamma, eint
#
# rate = (|u| + sqrt(gamma*p/rho)) * (1/dx)
# maxrate = max over cells
# return cfl/maxrate if maxrate != 0 else DBL_MAX

    .text
    .globl spark_cfldt
    .type spark_cfldt,@function
spark_cfldt:
    movsd   %xmm0, %xmm8
    movsd   %xmm1, %xmm9

    movsd   .Lone(%rip), %xmm2
    divsd   %xmm8, %xmm2
    movsd   %xmm2, %xmm10

    xorpd   %xmm11, %xmm11
    movupd  .Labsmask(%rip), %xmm12

    xorq    %rax, %rax
    testq   %rdi, %rdi
    jle     .Ldone_loop

.Lloop:
    movq    %rax, %rcx
    imulq   $56, %rcx, %rcx
    leaq    (%rsi, %rcx), %rdx

    movsd   0(%rdx), %xmm1
    movsd   8(%rdx), %xmm2
    movsd   32(%rdx), %xmm3
    movsd   40(%rdx), %xmm4

    mulsd   %xmm3, %xmm4
    divsd   %xmm1, %xmm4
    sqrtsd  %xmm4, %xmm4

    andpd   %xmm12, %xmm2

    addsd   %xmm4, %xmm2
    mulsd   %xmm10, %xmm2

    maxsd   %xmm2, %xmm11

    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lloop

.Ldone_loop:
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm11
    je      .Lzero

    movsd   %xmm9, %xmm0
    divsd   %xmm11, %xmm0
    ret

.Lzero:
    movsd   .Ldblmax(%rip), %xmm0
    ret

    .size spark_cfldt, .-spark_cfldt

    .section .rodata
.Lone:
    .quad 0x3ff0000000000000
.Ldblmax:
    .quad 0x7fefffffffffffff
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
