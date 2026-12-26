# double spark_cfldt(long n, const double *q, double dx, double cfl)
# Inputs:  %rdi = n, %rsi = q, %xmm0 = dx, %xmm1 = cfl
# Output:  %xmm0 = cfl / R*, or DBL_MAX if R* == 0

        .text
        .globl  spark_cfldt
        .type   spark_cfldt, @function
spark_cfldt:
        # lambda = 1 / dx
        movsd   .LC_one(%rip), %xmm2
        divsd   %xmm0, %xmm2            # xmm2 = lambda

        movapd  .LC_absmask(%rip), %xmm9    # mask that clears the sign bit
        xorpd   %xmm3, %xmm3            # xmm3 = R* = 0

        testq   %rdi, %rdi
        jle     .Ldone

.Lloop:
        # a^2 = (gamma * p) / rho
        movsd   40(%rsi), %xmm5         # gamma
        mulsd   32(%rsi), %xmm5         # gamma * p
        divsd   (%rsi), %xmm5           # / rho
        sqrtsd  %xmm5, %xmm5            # sqrt(a^2)

        # s = |u| + sqrt(a^2)
        movsd   8(%rsi), %xmm6          # u
        andpd   %xmm9, %xmm6            # |u|
        addsd   %xmm5, %xmm6            # s

        # R = s * lambda
        mulsd   %xmm2, %xmm6            # R_i

        # Update R* only if cfl*R_i > cfl*R* (false when R_i is NaN)
        movapd  %xmm6, %xmm7
        mulsd   %xmm1, %xmm7            # cfl * R_i
        movapd  %xmm3, %xmm8
        mulsd   %xmm1, %xmm8            # cfl * R*
        ucomisd %xmm8, %xmm7
        jbe     .Lnoupd
        movapd  %xmm6, %xmm3            # R* = R_i
.Lnoupd:
        addq    $56, %rsi               # advance one cell (7 doubles)
        decq    %rdi
        jnz     .Lloop

.Ldone:
        # If R* == 0, return DBL_MAX
        xorpd   %xmm4, %xmm4
        ucomisd %xmm4, %xmm3
        jp      .Ldiv                   # unordered: not equal to zero
        je      .Lmax
.Ldiv:
        movapd  %xmm1, %xmm0
        divsd   %xmm3, %xmm0            # cfl / R*
        ret
.Lmax:
        movsd   .LC_dblmax(%rip), %xmm0
        ret
        .size   spark_cfldt, .-spark_cfldt

        .section .rodata
        .align  16
.LC_absmask:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .align  8
.LC_one:
        .quad   0x3ff0000000000000      # 1.0
.LC_dblmax:
        .quad   0x7fefffffffffffff      # DBL_MAX

        .section .note.GNU-stack,"",@progbits
