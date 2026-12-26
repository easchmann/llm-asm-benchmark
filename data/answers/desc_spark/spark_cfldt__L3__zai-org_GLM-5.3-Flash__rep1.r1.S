# double spark_cfldt(long n, const double *q, double dx, double cfl)
#
# For every cell i (0 <= i < n), with rho=q[7i], u=q[7i+1], p=q[7i+4],
# gamma=q[7i+5]:  rate_i = (|u| + sqrt(gamma*p/rho)) / dx.
# Return cfl / max_i(rate_i); if max rate is zero, return DBL_MAX.
#
# GNU assembler, AT&T syntax, System V x86-64 Linux.
# rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
# Registers:
#   xmm3 = dx, xmm4 = max rate so far, xmm6 = cfl (preserved across loop)

    .section .rodata
    .align 16
.Labs_mask:
    .quad 0x7fffffffffffffff    # mask to clear sign bit of a double
    .quad 0x7fffffffffffffff
.Ldbl_max:
    .quad 0x7fefffffffffffff    # DBL_MAX (largest finite double)

    .text
    .globl spark_cfldt
    .type  spark_cfldt, @function
spark_cfldt:
    xorpd    %xmm4, %xmm4            # xmm4 = max rate so far (0.0)
    movapd   %xmm1, %xmm6            # xmm6 = cfl (keep across the loop)
    movapd   %xmm0, %xmm3            # xmm3 = dx

    test     %rdi, %rdi
    jle      .Lcheck                 # no cells (defensive; n >= 1 per spec)

    mov      %rdi, %rax              # rax = n (loop counter)
.Lloop:
    movsd    (%rsi), %xmm0           # xmm0 = rho
    movsd    8(%rsi), %xmm1          # xmm1 = u (x-velocity)
    movsd    32(%rsi), %xmm2         # xmm2 = p (pressure)
    movsd    40(%rsi), %xmm5         # xmm5 = gamma

    andpd    .Labs_mask(%rip), %xmm1 # xmm1 = |u|

    mulsd    %xmm2, %xmm5            # xmm5 = gamma * p
    divsd    %xmm0, %xmm5            # xmm5 = gamma*p / rho
    sqrtsd   %xmm5, %xmm5            # xmm5 = sound speed
    addsd    %xmm5, %xmm1            # xmm1 = |u| + c_s
    divsd    %xmm3, %xmm1            # xmm1 = rate = (|u| + c_s) / dx

    maxsd    %xmm1, %xmm4            # xmm4 = max(xmm4, rate)

    add      $56, %rsi               # advance to next cell (7 doubles)
    dec      %rax
    jne      .Lloop

.Lcheck:
    xorpd    %xmm0, %xmm0            # xmm0 = 0.0
    ucomisd  %xmm0, %xmm4            # compare max rate with 0
    jne      .Ldivide                # max rate != 0 -> cfl / max rate
    je       .Lbig                   # max rate == 0 -> DBL_MAX
    jp       .Ldivide                # NaN (cannot occur) -> do division anyway

.Lbig:
    movsd    .Ldbl_max(%rip), %xmm0
    ret

.Ldivide:
    movapd   %xmm6, %xmm0            # xmm0 = cfl
    divsd    %xmm4, %xmm0            # xmm0 = cfl / max rate
    ret

    .size spark_cfldt, .-spark_cfldt
