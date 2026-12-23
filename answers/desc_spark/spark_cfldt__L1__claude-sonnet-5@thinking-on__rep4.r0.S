        .section .rodata
        .align 16
abs_mask:
        .quad 0x7fffffffffffffff
        .quad 0x7fffffffffffffff

        .align 8
one_const:
        .double 1.0

dbl_max:
        .quad 0x7fefffffffffffff

        .text
        .globl spark_cfldt
        .type spark_cfldt, @function
spark_cfldt:
        # rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
        xorpd   %xmm10, %xmm10          # maxrate = 0.0
        movsd   one_const(%rip), %xmm8
        divsd   %xmm0, %xmm8            # xmm8 = 1.0 / dx

        testq   %rdi, %rdi
        jle     .Lafter_loop

.Lloop:
        movsd   (%rsi), %xmm2           # rho
        movsd   8(%rsi), %xmm3          # u
        movsd   32(%rsi), %xmm4         # p
        movsd   40(%rsi), %xmm5         # gamma

        mulsd   %xmm5, %xmm4            # xmm4 = gamma * p
        divsd   %xmm2, %xmm4            # xmm4 = gamma * p / rho
        sqrtsd  %xmm4, %xmm4            # xmm4 = sqrt(gamma * p / rho)

        andpd   abs_mask(%rip), %xmm3   # xmm3 = |u|
        addsd   %xmm4, %xmm3            # xmm3 = |u| + sqrt(...)
        mulsd   %xmm8, %xmm3            # xmm3 = (|u| + sqrt(...)) * (1/dx)

        maxsd   %xmm3, %xmm10           # maxrate = max(maxrate, rate)

        addq    $56, %rsi
        decq    %rdi
        jnz     .Lloop

.Lafter_loop:
        xorpd   %xmm0, %xmm0
        ucomisd %xmm0, %xmm10
        je      .Lzero_case

        movsd   %xmm1, %xmm0
        divsd   %xmm10, %xmm0           # cfl / maxrate
        ret

.Lzero_case:
        movsd   dbl_max(%rip), %xmm0
        ret

        .size spark_cfldt, . - spark_cfldt
