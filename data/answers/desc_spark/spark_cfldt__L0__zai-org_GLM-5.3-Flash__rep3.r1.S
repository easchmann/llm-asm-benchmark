# spark_cfldt - compute a stable time step from primitive HD state.
#
#   double spark_cfldt(long n, const double *q, double dx, double cfl)
#
#   Per cell i (7 doubles each: dens, velx, vely, velz, pres, gamma, rhoe):
#       rate = (|velx| + sqrt(gamma * pres / dens)) / dx
#   maxrate is the maximum rate over all cells (compared through
#   rate*cfl > maxrate*cfl, exactly as in the reference code).
#   Returns cfl / maxrate if maxrate != 0.0, otherwise DBL_MAX.
#
# System V AMD64 calling convention:
#   n   -> rdi        q -> rsi        dx -> xmm0        cfl -> xmm1
#   result -> xmm0
#
# Only SSE2 instructions are used (movsd/divsd/mulsd/addsd/sqrtsd/
# andpd/comisd/movaps/pxor/movq) plus x86-64 integer ops.

    .text
    .globl  spark_cfldt
    .type   spark_cfldt,@function
    .balign 16
spark_cfldt:
        movq    %rdi, %rax              # loop counter = n
        movsd   .Lone(%rip), %xmm6      # 1.0
        divsd   %xmm0, %xmm6            # xmm6 = 1.0 / dx
        movaps  %xmm6, %xmm0            # xmm0 = inv
        pxor    %xmm2, %xmm2            # xmm2 = maxrate = 0.0
        pxor    %xmm3, %xmm3            # xmm3 = maxrate * cfl = 0.0
        testq   %rax, %rax
        jle     .Ldone                  # n <= 0: loop never runs

.Lloop:
        # c = q + 7*i ; rsi points at the current cell
        movsd   8(%rsi), %xmm4          # u = c[VELX]
        andpd   .Labsmask(%rip), %xmm4  # u = |u|
        movsd   40(%rsi), %xmm5         # gamma = c[GAMC]
        mulsd   32(%rsi), %xmm5         # gamma * pressure
        divsd   0(%rsi), %xmm5          # / density
        sqrtsd  %xmm5, %xmm5            # sound speed
        addsd   %xmm4, %xmm5            # |u| + cs
        mulsd   %xmm0, %xmm5            # rate = (...) * inv
        movaps  %xmm5, %xmm4            # xmm4 = raw rate (saved)
        mulsd   %xmm1, %xmm5            # xmm5 = rate * cfl
        comisd  %xmm3, %xmm5            # rate*cfl > maxrate*cfl ?
        jbe     .Lskip                  # (unordered/<= -> no update)
        movaps  %xmm4, %xmm2            # maxrate      = rate
        movaps  %xmm5, %xmm3            # maxrate*cfl  = rate*cfl
.Lskip:
        addq    $56, %rsi               # advance to next cell (7 doubles)
        decq    %rax
        jne     .Lloop

.Ldone:
        movq    %xmm2, %rax             # check maxrate != 0.0 (bit pattern)
        testq   %rax, %rax
        jne     .Ldivide
        movsd   .Ldbl_max(%rip), %xmm0  # maxrate == 0.0 -> DBL_MAX
        ret
.Ldivide:
        divsd   %xmm2, %xmm1            # xmm1 = cfl / maxrate
        movaps  %xmm1, %xmm0
        ret

.Lend:
# .size must appear while the current location is still in .text; place it
# before the .rodata literals below so the expression is a constant.
    .size   spark_cfldt, .Lend - spark_cfldt

    .section .rodata
    .balign 16
.Labsmask:  .quad 0x7fffffffffffffff        # |x| mask for andpd (16 bytes)
            .quad 0x7fffffffffffffff
.Lone:      .quad 0x3ff0000000000000        # 1.0
.Ldbl_max:  .quad 0x7fefffffffffffff        # DBL_MAX
