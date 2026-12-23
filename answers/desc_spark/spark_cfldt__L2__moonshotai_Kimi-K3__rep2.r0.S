# spark_cfldt: CFL timestep
# System V AMD64: rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
# Returns dt in xmm0.

    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function
spark_cfldt:
    movsd   .LC_one(%rip), %xmm2
    divsd   %xmm0, %xmm2            # xmm2 = lambda = 1/dx
    movsd   .LC_abs(%rip), %xmm8    # mask to clear the sign bit
    xorpd   %xmm3, %xmm3            # xmm3 = R* = 0
    xorpd   %xmm4, %xmm4            # xmm4 = cfl*R* = 0
    imulq   $56, %rdi, %rdx
    addq    %rsi, %rdx              # rdx = end pointer (q + 7*n doubles)

.Lscf_loop:
    movsd   0(%rsi), %xmm0          # rho  = q[7i+0]
    movsd   8(%rsi), %xmm5          # u    = q[7i+1]
    movsd   32(%rsi), %xmm6         # p    = q[7i+4]
    mulsd   40(%rsi), %xmm6         # p*gamma
    divsd   %xmm0, %xmm6            # a^2 = gamma*p/rho
    sqrtsd  %xmm6, %xmm6            # sqrt(a^2)
    andpd   %xmm8, %xmm5            # |u|
    addsd   %xmm5, %xmm6            # s = |u| + sqrt(a^2)
    mulsd   %xmm2, %xmm6            # R = s*lambda
    movsd   %xmm1, %xmm7
    mulsd   %xmm6, %xmm7            # cfl*R
    comisd  %xmm4, %xmm7            # cfl*R > cfl*R* ?
    jbe     .Lscf_skip
    movsd   %xmm6, %xmm3            # R* = R
    movsd   %xmm7, %xmm4            # cfl*R* = cfl*R
.Lscf_skip:
    addq    $56, %rsi
    cmpq    %rdx, %rsi
    jb      .Lscf_loop

    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm3            # R* == 0 ?
    je      .Lscf_max
    movsd   %xmm1, %xmm0            # cfl
    divsd   %xmm3, %xmm0            # dt = cfl / R*
    ret
.Lscf_max:
    movsd   .LC_dblmax(%rip), %xmm0 # dt = DBL_MAX
    ret
    .size   spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 8
.LC_one:
    .double 1.0
    .align 8
.LC_abs:
    .quad   0x7fffffffffffffff
    .align 8
.LC_dblmax:
    .quad   0x7fefffffffffffff      # DBL_MAX
