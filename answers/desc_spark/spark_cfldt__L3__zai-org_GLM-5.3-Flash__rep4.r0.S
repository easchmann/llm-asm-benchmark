# spark_cfldt(long n, const double *q, double dx, double cfl)
#
# q contains n cells, 7 doubles each:
#   [0] density   [1] vx  [2] vy  [3] vz  [4] pressure  [5] gamma  [6] unused
#
# For each cell:
#   rate = (|vx| + sqrt(gamma * p / rho)) / dx
# Return cfl / max(rate), or DBL_MAX if the max rate is zero.
#
# Strategy: since dx > 0 is constant, max over cells of ((|vx|+c)/dx)
# equals (1/dx) * max(|vx|+c).  So we track max(|vx|+c) in a register
# and do a single division at the end:  result = cfl * dx / maxrate.

    .text
    .globl  spark_cfldt
    .p2align 4
spark_cfldt:
    # %rdi = n, %rsi = q, %xmm0 = dx, %xmm1 = cfl
    # %xmm4 = running max of (|vx| + c) over all cells
    # %xmm5, %xmm6 = scratch

    xorpd   %xmm4, %xmm4            # max rate contribution = 0.0

    test    %rdi, %rdi
    jle     .Ldone                  # n <= 0 (spec says n >= 1): max stays 0

.Lloop:
    # c = sqrt(gamma * pressure / density)
    movsd   40(%rsi), %xmm5         # gamma
    mulsd   32(%rsi), %xmm5         # gamma * p
    divsd   0(%rsi),  %xmm5         # gamma * p / rho
    sqrtsd  %xmm5, %xmm5            # sound speed c

    # |vx|
    movsd   8(%rsi), %xmm6          # x-velocity
    andpd   .Labsmask(%rip), %xmm6  # clear sign bit -> |vx|

    addsd   %xmm6, %xmm5            # |vx| + c
    maxsd   %xmm5, %xmm4            # running maximum

    add     $56, %rsi               # advance to next cell (7 doubles)
    dec     %rdi
    jne     .Lloop

.Ldone:
    mulsd   %xmm1, %xmm0            # xmm0 = dx * cfl

    # If max(|vx|+c) == 0, every rate is zero -> return DBL_MAX,
    # otherwise return (dx*cfl)/maxrate.
    pxor    %xmm5, %xmm5
    ucomisd %xmm5, %xmm4
    jne     .Ldiv                   # maxrate > 0 : normal path

    # maxrate == 0 : load DBL_MAX = 0x7FEFFFFFFFFFFFFF
    movabs  $0x7FEFFFFFFFFFFFFF, %rax
    movq    %rax, %xmm0
    ret

.Ldiv:
    divsd   %xmm4, %xmm0            # xmm0 = (dx * cfl) / maxrate
    ret

    .section .rodata
    .p2align 4
.Labsmask:
    .quad   0x7FFFFFFFFFFFFFFF      # absolute-value mask (sign bit cleared)
    .quad   0x7FFFFFFFFFFFFFFF
