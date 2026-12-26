    .text
    .globl spark_cfldt
    .type spark_cfldt,@function

spark_cfldt:
    # rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
    movsd   %xmm1, %xmm3            # keep cfl in xmm3
    movsd   .Lone(%rip), %xmm2
    divsd   %xmm0, %xmm2            # xmm2 = lambda = 1/dx

    xorpd   %xmm5, %xmm5            # Rstar = 0.0
    xorq    %rax, %rax              # i = 0
    movq    %rsi, %rcx              # pointer into q

.Lloop:
    cmpq    %rdi, %rax
    jge     .Ldone

    movsd   (%rcx), %xmm6           # rho
    movsd   8(%rcx), %xmm7          # u
    movsd   32(%rcx), %xmm8         # p
    movsd   40(%rcx), %xmm9         # gamma

    mulsd   %xmm8, %xmm9            # gamma*p
    divsd   %xmm6, %xmm9            # a2 = gamma*p/rho
    sqrtsd  %xmm9, %xmm9            # sqrt(a2)

    andpd   .Labsmask(%rip), %xmm7  # |u|
    addsd   %xmm9, %xmm7            # s = |u| + sqrt(a2)
    mulsd   %xmm2, %xmm7            # R_i = s*lambda

    maxsd   %xmm7, %xmm5            # Rstar = max(Rstar, R_i)

    addq    $56, %rcx
    incq    %rax
    jmp     .Lloop

.Ldone:
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm5
    je      .Lzero

    divsd   %xmm5, %xmm3            # cfl / Rstar
    movsd   %xmm3, %xmm0
    ret

.Lzero:
    movsd   .Ldblmax(%rip), %xmm0
    ret

    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 8
.Lone:
    .quad 0x3ff0000000000000      # 1.0

    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .align 8
.Ldblmax:
    .quad 0x7fefffffffffffff      # DBL_MAX
