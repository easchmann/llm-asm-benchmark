# double spark_cfldt(long n, const double *q, double dx, double cfl)
#
# n   -> %rdi
# q   -> %rsi
# dx  -> %xmm0
# cfl -> %xmm1
#
# Returns cfl / max_rate, or DBL_MAX if max_rate == 0.

    .text
    .globl spark_cfldt
    .type spark_cfldt, @function

spark_cfldt:
    # Save dx and cfl (they are in xmm0/xmm1, callee-safe registers aren't
    # needed for xmm but we need them across the loop; keep them in xmm.)
    movsd   %xmm0, %xmm8        # xmm8 = dx
    movsd   %xmm1, %xmm9        # xmm9 = cfl

    movsd   %xmm8, %xmm10
    movsd   %xmm10, %xmm10      # just keep dx copy; compute inv_dx
    movsd   .Lone(%rip), %xmm10
    divsd   %xmm8, %xmm10       # xmm10 = 1/dx

    xorpd   %xmm2, %xmm2        # xmm2 = max_rate = 0.0
    xorq    %rax, %rax          # rax = i = 0

.Lloop:
    cmpq    %rdi, %rax
    jge     .Ldone_loop

    # pointer to cell i: q + (7*i)*8 bytes = q + 56*i
    movq    %rax, %rcx
    imulq   $56, %rcx, %rcx
    addq    %rsi, %rcx

    movsd   0(%rcx), %xmm3      # density
    movsd   8(%rcx), %xmm4      # x-velocity
    movsd   32(%rcx), %xmm5     # pressure
    movsd   40(%rcx), %xmm6     # gamma

    # |x-velocity|
    movsd   .Labsmask(%rip), %xmm7
    andpd   %xmm7, %xmm4        # xmm4 = fabs(vx)

    # sound speed = sqrt(gamma * pressure / density)
    mulsd   %xmm5, %xmm6        # gamma*pressure
    divsd   %xmm3, %xmm6        # gamma*pressure/density
    sqrtsd  %xmm6, %xmm6        # sound speed

    addsd   %xmm6, %xmm4        # |vx| + c
    mulsd   %xmm10, %xmm4       # rate = (|vx|+c) / dx

    maxsd   %xmm4, %xmm2        # max_rate = max(max_rate, rate)

    incq    %rax
    jmp     .Lloop

.Ldone_loop:
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm2
    je      .Lzero_rate

    movsd   %xmm9, %xmm0
    divsd   %xmm2, %xmm0
    ret

.Lzero_rate:
    movsd   .Ldblmax(%rip), %xmm0
    ret

    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .align 8
.Lone:
    .double 1.0

    .align 8
.Ldblmax:
    .quad 0x7fefffffffffffff
