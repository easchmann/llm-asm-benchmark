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
    # The algorithm:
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

    # We'll keep R* in xmm2 (initially 0.0)
    xorps       %xmm2, %xmm2          # R* = 0.0

    # Compute 1/dx in xmm3
    movsd       %xmm0, %xmm3
    movsd       .L_one(%rip), %xmm4
    divsd       %xmm3, %xmm4          # xmm4 = 1.0 / dx

    # Loop over n cells
    test        %rdi, %rdi
    jle         .L_done               # if n <= 0, skip loop

    xorl        %eax, %eax            # i = 0
.L_loop:
    # Load rho, u, p, gamma
    movapd      (%rsi,%rax,8), %xmm5   # xmm5 = [q[7i], q[7i+1]] (rho, u)
    movapd      16(%rsi,%rax,8), %xmm6 # xmm6 = [q[7i+2], q[7i+3]]
    movapd      32(%rsi,%rax,8), %xmm7 # xmm7 = [q[7i+4], q[7i+5]] (p, gamma)
    # Actually, the layout is 7 doubles per cell, but we only need the specific ones.
    # Let's load the specific values more directly:
    # rho at offset 0, u at offset 8, p at offset 32, gamma at offset 40

    # Reload correctly:
    movsd       0(%rsi,%rax,8), %xmm5  # rho
    movsd       8(%rsi,%rax,8), %xmm6  # u
    movsd       32(%rsi,%rax,8), %xmm7 # p
    movsd       40(%rsi,%rax,8), %xmm8 # gamma

    # Compute a2 = gamma * p / rho
    mulsd       %xmm7, %xmm8          # gamma * p
    divsd       %xmm5, %xmm8          # (gamma * p) / rho = a2

    # Compute sqrt(a2)
    sqrtsd      %xmm8, %xmm8          # a = sqrt(a2)

    # Compute |u|
    movsd       %xmm6, %xmm9
    andpd       .L_abs_mask(%rip), %xmm9  # clear sign bit

    # s = |u| + a
    addsd       %xmm8, %xmm9          # s

    # R_i = s * (1/dx)
    mulsd       %xmm4, %xmm9          # R_i

    # R* = max(R*, R_i)
    maxsd       %xmm9, %xmm2

    # Advance to next cell
    addq        $7, %rax              # 7 doubles per cell
    decq        %rdi
    jnz         .L_loop

.L_done:
    # Now check if R* == 0.0
    xorps       %xmm5, %xmm5
    ucomisd     %xmm5, %xmm2
    je          .L_zero_radius        # if R* == 0.0, return DBL_MAX

    # Otherwise return cfl / R*
    movsd       .L_dbl_max(%rip), %xmm0   # not needed, we'll compute
    movsd       %xmm1, %xmm0          # cfl
    divsd       %xmm2, %xmm0          # cfl / R*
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
