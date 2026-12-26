    .text
    .globl spark_cfldt
    .type spark_cfldt, @function

spark_cfldt:
    # Arguments:
    #   rdi = n (long)
    #   rsi = q (const double*)
    #   xmm0 = dx (double)
    #   xmm1 = cfl (double)
    #
    # Algorithm:
    #   R* = 0
    #   for i in 0..n-1:
    #       rho = q[7*i]
    #       u   = q[7*i+1]
    #       p   = q[7*i+4]
    #       gamma = q[7*i+5]
    #       a2 = gamma * p / rho
    #       a  = sqrt(a2)
    #       s  = |u| + a
    #       R_i = s / dx
    #       R* = max(R*, R_i)
    #   if R* == 0: return DBL_MAX
    #   else: return cfl / R*

    # Keep R* in xmm2, initialized to 0.0
    xorps       %xmm2, %xmm2

    # Compute 1/dx in xmm3
    movsd       %xmm0, %xmm3
    movsd       .L_one(%rip), %xmm4
    divsd       %xmm3, %xmm4          # xmm4 = 1.0 / dx

    # Loop over n cells
    test        %rdi, %rdi
    jle         .L_done

    xorl        %eax, %eax            # i = 0 (as double-index)
.L_loop:
    # Load the needed values
    movsd       0(%rsi,%rax,8), %xmm5  # rho
    movsd       8(%rsi,%rax,8), %xmm6  # u
    movsd       32(%rsi,%rax,8), %xmm7 # p
    movsd       40(%rsi,%rax,8), %xmm8 # gamma

    # Compute a2 = gamma * p / rho
    mulsd       %xmm7, %xmm8          # gamma * p
    divsd       %xmm5, %xmm8          # (gamma * p) / rho = a2

    # sqrt(a2)
    sqrtsd      %xmm8, %xmm8          # a = sqrt(a2)

    # |u|
    movsd       %xmm6, %xmm9
    andpd       .L_abs_mask(%rip), %xmm9

    # s = |u| + a
    addsd       %xmm8, %xmm9

    # R_i = s * (1/dx)
    mulsd       %xmm4, %xmm9

    # R* = max(R*, R_i)
    maxsd       %xmm9, %xmm2

    # Advance to next cell (7 doubles per cell)
    addq        $7, %rax
    decq        %rdi
    jnz         .L_loop

.L_done:
    # If R* == 0.0, return DBL_MAX
    xorps       %xmm5, %xmm5
    ucomisd     %xmm5, %xmm2
    je          .L_zero_radius

    # Return cfl / R*
    movsd       %xmm1, %xmm0
    divsd       %xmm2, %xmm0
    ret

.L_zero_radius:
    movsd       .L_dbl_max(%rip), %xmm0
    ret

.section .rodata
.align 8
.L_one:
    .double 1.0
.L_abs_mask:
    .quad 0x7fffffffffffffff
.L_dbl_max:
    .double 1.7976931348623157e+308   # DBL_MAX

.size spark_cfldt, .-spark_cfldt
