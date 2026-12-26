    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .align 8
.Lone:
    .double 1.0

    .section .text
    .globl spark_cfldt
    .type spark_cfldt, @function

spark_cfldt:
    # rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl

    movsd   %xmm1, %xmm9          # xmm9 = cfl (kept for later)
    movsd   %xmm0, %xmm10         # xmm10 = dx

    movsd   .Lone(%rip), %xmm8
    divsd   %xmm10, %xmm8         # xmm8 = 1.0 / dx

    pxor    %xmm12, %xmm12        # xmm12 = maxrate = 0.0

    xorq    %rax, %rax            # i = 0
    testq   %rdi, %rdi
    jle     .Ldone

.Lloop:
    movsd   (%rsi), %xmm0         # rho
    movsd   8(%rsi), %xmm1        # u
    movsd   32(%rsi), %xmm2       # p
    movsd   40(%rsi), %xmm3       # gamma

    mulsd   %xmm2, %xmm3          # gamma * p
    divsd   %xmm0, %xmm3          # (gamma*p)/rho
    sqrtsd  %xmm3, %xmm3          # sqrt(gamma*p/rho)

    andpd   .Labsmask(%rip), %xmm1   # |u|
    addsd   %xmm1, %xmm3             # |u| + sqrt(gamma*p/rho)
    mulsd   %xmm8, %xmm3             # rate = ( |u| + sqrt(...) ) / dx

    maxsd   %xmm3, %xmm12            # maxrate = max(maxrate, rate)

    addq    $56, %rsi              # advance to next cell (7*8 bytes)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lloop

.Ldone:
    pxor    %xmm0, %xmm0
    ucomisd %xmm12, %xmm0          # compare 0.0 with maxrate
    je      .Lzero

    movsd   %xmm9, %xmm0
    divsd   %xmm12, %xmm0          # cfl / maxrate
    ret

.Lzero:
    movabsq $0x7fefffffffffffff, %rax   # DBL_MAX bit pattern
    movq    %rax, %xmm0
    ret

    .size spark_cfldt, .-spark_cfldt
