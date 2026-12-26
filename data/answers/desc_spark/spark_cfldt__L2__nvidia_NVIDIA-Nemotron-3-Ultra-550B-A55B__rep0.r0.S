.section .rodata
.align 16
const_one:        .double 1.0
const_abs_mask:   .long 0xffffffff, 0x7fffffff, 0, 0
const_dbl_max:    .double 1.7976931348623157e+308

.section .text
.globl spark_cfldt
.type spark_cfldt, @function
spark_cfldt:
    # rdi = n (long)
    # rsi = q (const double*)
    # xmm0 = dx (double)
    # xmm1 = cfl (double)

    # Compute lambda = 1.0 / dx
    movsd   const_one(%rip), %xmm2      # xmm2 = 1.0
    divsd   %xmm0, %xmm2                # xmm2 = 1.0 / dx = lambda
    movsd   %xmm1, %xmm3                # xmm3 = cfl
    xorpd   %xmm4, %xmm4                # xmm4 = max_R = 0.0
    movapd  const_abs_mask(%rip), %xmm6 # xmm6 = absolute value mask

    test    %rdi, %rdi
    jle     .Lend_loop                  # n >= 1 per spec, but safe

.Lloop:
    # Load cell data (7 doubles per cell)
    movsd   (%rsi), %xmm0               # rho  (offset 0)
    movsd   8(%rsi), %xmm1              # u    (offset 8)
    movsd   32(%rsi), %xmm7             # p    (offset 32)
    movsd   40(%rsi), %xmm8             # gamma (offset 40)

    # a2 = gamma * p / rho
    mulsd   %xmm7, %xmm8                # gamma * p
    divsd   %xmm0, %xmm8                # a2

    # a = sqrt(a2)
    sqrtsd  %xmm8, %xmm8                # a

    # s = |u| + a
    andpd   %xmm6, %xmm1                # |u|
    addsd   %xmm8, %xmm1                # s

    # R = s * lambda
    mulsd   %xmm2, %xmm1                # R

    # max_R = max(max_R, R)
    maxsd   %xmm1, %xmm4

    # Next cell
    add     $56, %rsi                   # 7 * 8 = 56 bytes
    dec     %rdi
    jnz     .Lloop

.Lend_loop:
    # Result = cfl / max_R if max_R != 0 else DBL_MAX
    xorpd   %xmm0, %xmm0                # zero
    ucomisd %xmm4, %xmm0
    je      .Lreturn_dblmax

    divsd   %xmm4, %xmm3                # cfl / max_R
    movsd   %xmm3, %xmm0
    ret

.Lreturn_dblmax:
    movsd   const_dbl_max(%rip), %xmm0
    ret

.size spark_cfldt, .-spark_cfldt
