# double spark_cfldt(long n, const double *q, double dx, double cfl)
#
# System V AMD64 ABI:
#   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl, return value in xmm0
#
# Cell layout: 7 doubles (56 bytes) per cell.
#   offset  0: density (rho)
#   offset  8: x-velocity (u)
#   offset 16: y-velocity
#   offset 24: z-velocity
#   offset 32: pressure (p)
#   offset 40: gamma
#   offset 48: internal energy

        .section .rodata
        .align  16
.Labsmask:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .align  8
.Lone:
        .double 1.0
.Ldblmax:
        .quad   0x7fefffffffffffff      # DBL_MAX

        .text
        .globl  spark_cfldt
        .type   spark_cfldt, @function
spark_cfldt:
        movsd   .Lone(%rip), %xmm2
        divsd   %xmm0, %xmm2            # xmm2 = inv = 1.0 / dx
        xorpd   %xmm3, %xmm3            # xmm3 = maxrate = 0.0

        movq    %rdi, %rcx              # rcx = remaining cells
        testq   %rcx, %rcx
        jle     .Ldone

.Lloop:
        movsd   8(%rsi), %xmm4          # u
        andpd   .Labsmask(%rip), %xmm4  # xmm4 = |u|

        movsd   40(%rsi), %xmm5         # gamma
        mulsd   32(%rsi), %xmm5         # gamma * p
        divsd   (%rsi), %xmm5           # / rho
        sqrtsd  %xmm5, %xmm5            # sound speed

        addsd   %xmm5, %xmm4            # |u| + c
        mulsd   %xmm2, %xmm4            # rate = (|u| + c) * (1/dx)

        # maxrate = (rate > maxrate) ? rate : maxrate
        # maxsd returns the source operand when either input is NaN,
        # so a NaN rate leaves maxrate unchanged.
        maxsd   %xmm3, %xmm4
        movapd  %xmm4, %xmm3

        addq    $56, %rsi
        decq    %rcx
        jnz     .Lloop

.Ldone:
        xorpd   %xmm4, %xmm4
        ucomisd %xmm4, %xmm3            # compare maxrate with 0.0
        jne     .Lnonzero
        jp      .Lnonzero               # unordered counts as nonzero

        movsd   .Ldblmax(%rip), %xmm0   # maxrate == 0 -> DBL_MAX
        ret

.Lnonzero:
        movapd  %xmm1, %xmm0            # cfl
        divsd   %xmm3, %xmm0            # cfl / maxrate
        ret

        .size   spark_cfldt, .-spark_cfldt

        .section .note.GNU-stack,"",@progbits
