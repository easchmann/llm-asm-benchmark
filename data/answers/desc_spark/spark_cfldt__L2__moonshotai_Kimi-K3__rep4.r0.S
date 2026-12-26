    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function

# double spark_cfldt(long n, const double *q, double dx, double cfl)
#   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
spark_cfldt:
    movsd   .Lone(%rip), %xmm2
    divsd   %xmm0, %xmm2              # xmm2 = lambda = 1/dx

    xorpd   %xmm8, %xmm8              # xmm8 = cfl * R*  (running max product)
    xorpd   %xmm9, %xmm9              # xmm9 = R*        (running max)
    movsd   .Labsmask(%rip), %xmm10   # mask for |u|

.Lloop:
    movsd   0(%rsi), %xmm3            # rho
    movsd   8(%rsi), %xmm4            # u
    andpd   %xmm10, %xmm4             # |u|
    movsd   32(%rsi), %xmm5           # p
    mulsd   40(%rsi), %xmm5           # gamma * p
    divsd   %xmm3, %xmm5              # a^2 = gamma*p / rho
    sqrtsd  %xmm5, %xmm5              # a = sqrt(a^2)
    addsd   %xmm4, %xmm5              # s = |u| + a
    mulsd   %xmm2, %xmm5              # R = s * lambda
    movapd  %xmm1, %xmm6
    mulsd   %xmm5, %xmm6              # cfl * R

    ucomisd %xmm8, %xmm6              # cfl*R  vs  cfl*R*
    jbe     .Lskip                    # update only if strictly greater
    movapd  %xmm5, %xmm9              # R* = R
    movapd  %xmm6, %xmm8              # cfl*R* = cfl*R
.Lskip:
    addq    $56, %rsi                 # next cell (7 doubles)
    decq    %rdi
    jne     .Lloop

    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm9              # R* == 0 ?
    je      .Ldblmax
    movapd  %xmm1, %xmm0
    divsd   %xmm9, %xmm0              # cfl / R*
    ret

.Ldblmax:
    movabsq $0x7fefffffffffffff, %rax # DBL_MAX
    movq    %rax, %xmm0
    ret

    .size   spark_cfldt, .-spark_cfldt

    .section .rodata.cst8, "aM", @progbits, 8
    .align 8
.Lone:
    .double 1.0
.Labsmask:
    .quad   0x7fffffffffffffff

    .section .note.GNU-stack, "", @progbits
