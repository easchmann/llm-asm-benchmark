.section .rodata
.align 8
one:
    .double 1.0
zero:
    .double 0.0
abs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
dbl_max:
    .double 1.7976931348623157e+308

.section .text
.globl spark_cfldt
.type spark_cfldt, @function
spark_cfldt:
    # rdi = n (long)
    # rsi = q (const double *)
    # xmm0 = dx (double)
    # xmm1 = cfl (double)
    # Returns double in xmm0

    # Compute inv_dx = 1.0 / dx
    vmovsd  one, %xmm4          # xmm4 = 1.0
    vdivsd  %xmm0, %xmm4, %xmm2 # xmm2 = inv_dx = 1.0 / dx

    # max_R = 0.0
    vxorpd  %xmm3, %xmm3, %xmm3

    # Load absolute value mask (for |u|)
    vmovq   abs_mask, %xmm9     # xmm9 = 0x7FFFFFFFFFFFFFFF (sign bit clear)

    # Loop over cells (n >= 1)
    testq   %rdi, %rdi
    jle     .Lend_loop

.Lloop:
    # Load cell data (7 doubles per cell, offsets in bytes)
    vmovsd  (%rsi), %xmm4       # rho   (index 0)
    vmovsd  8(%rsi), %xmm5      # u     (index 1)
    vmovsd  32(%rsi), %xmm6     # p     (index 4)
    vmovsd  40(%rsi), %xmm7     # gamma (index 5)

    # a2 = gamma * p / rho
    vmulsd  %xmm6, %xmm7, %xmm8 # xmm8 = gamma * p
    vdivsd  %xmm4, %xmm8, %xmm8 # xmm8 = a2

    # a = sqrt(a2)
    vsqrtsd %xmm8, %xmm8, %xmm8 # xmm8 = sqrt(a2)

    # abs_u = |u|
    vandpd  %xmm9, %xmm5, %xmm5 # clear sign bit

    # s = abs_u + a
    vaddsd  %xmm8, %xmm5, %xmm5 # xmm5 = s

    # R = s * inv_dx
    vmulsd  %xmm2, %xmm5, %xmm5 # xmm5 = R

    # max_R = max(max_R, R)
    vmaxsd  %xmm5, %xmm3, %xmm3 # xmm3 = max_R

    # Advance to next cell
    addq    $56, %rsi           # 7 * 8 bytes
    decq    %rdi
    jnz     .Lloop

.Lend_loop:
    # If max_R == 0 return DBL_MAX
    vucomisd zero, %xmm3
    je      .Lreturn_dbl_max

    # result = cfl / max_R
    vdivsd  %xmm3, %xmm1, %xmm0
    ret

.Lreturn_dbl_max:
    vmovsd  dbl_max, %xmm0
    ret

.size spark_cfldt, .-spark_cfldt
