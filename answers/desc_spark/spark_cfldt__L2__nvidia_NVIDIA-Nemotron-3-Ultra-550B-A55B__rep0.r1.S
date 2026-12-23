.section .rodata
.align 16
const_one:        .double 1.0
.align 16
const_abs_mask:   .long 0xffffffff, 0x7fffffff, 0xffffffff, 0x7fffffff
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
    movsd   %xmm1, %xmm3                # xmm3 = cfl (save cfl)
    xorpd   %xmm4, %xmm4                # xmm4 = max_R = 0.0
    movapd  const_abs_mask(%rip), %xmm6 # xmm6 = absolute value mask (16-byte aligned)

    test    %rdi, %rdi
    jle     .Lend_loop                  # n >= 1 per spec, but safe guard

.Lloop:
    # Load cell data (7 doubles per cell: rho, ux, uy, uz, p, gamma, e_int)
    movsd   (%rsi), %xmm0               # rho  (offset 0)
    movsd   8(%rsi), %xmm1              # ux   (offset 8)
    movsd   32(%rsi), %xmm7             # p    (offset 32)
    movsd   40(%rsi), %xmm8             # gamma (offset 40)

    # a2 = gamma * p / rho
    mulsd   %xmm7, %xmm8                # xmm8 = gamma * p
    divsd   %xmm0, %xmm8                # xmm8 = a2 = gamma * p / rho

    # a = sqrt(a2)
    sqrtsd  %xmm8, %xmm8                # xmm8 = a = sqrt(a2)

    # s = |ux| + a
    andpd   %xmm6, %xmm1                # xmm1 = |ux| (mask clears sign bit)
    addsd   %xmm8, %xmm1                # xmm1 = s = |ux| + a

    # R = s * lambda
    mulsd   %xmm2, %xmm1                # xmm1 = R = s * lambda

    # max_R = max(max_R, R)
    maxsd   %xmm1, %xmm4                # xmm4 = max(max_R, R)

    # Next cell
    add     $56, %rsi                   # 7 * 8 = 56 bytes per cell
    dec     %rdi
    jnz     .Lloop

.Lend_loop:
    # Result = cfl / max_R if max_R != 0 else DBL_MAX
    xorpd   %xmm0, %xmm0                # xmm0 = 0.0
    ucomisd %xmm4, %xmm0                # Compare max_R with 0.0
    je      .Lreturn_dblmax             # Jump if max_R == 0 (ZF=1)

    divsd   %xmm4, %xmm3                # xmm3 = cfl / max_R
    movsd   %xmm3, %xmm0                # Return value in xmm0
    ret

.Lreturn_dblmax:
    movsd   const_dbl_max(%rip), %xmm0  # Return DBL_MAX
    ret

.size spark_cfldt, .-spark_cfldt
