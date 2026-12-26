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
    vmovsd  xmm4, [rel one]      # xmm4 = 1.0
    vdivsd  xmm2, xmm4, xmm0     # xmm2 = inv_dx = 1.0 / dx

    # max_R = 0.0
    vxorpd  xmm3, xmm3, xmm3

    # Loop over cells (n >= 1)
    test    rdi, rdi
    jle     .Lend_loop

.Lloop:
    # Load cell data (7 doubles per cell, offsets in bytes)
    vmovsd  xmm4, [rsi]          # rho   (index 0)
    vmovsd  xmm5, [rsi + 8]      # u     (index 1)
    vmovsd  xmm6, [rsi + 32]     # p     (index 4)
    vmovsd  xmm7, [rsi + 40]     # gamma (index 5)

    # a2 = gamma * p / rho
    vmulsd  xmm8, xmm7, xmm6     # gamma * p
    vdivsd  xmm8, xmm8, xmm4     # a2

    # a = sqrt(a2)
    vsqrtsd xmm8, xmm8, xmm8

    # abs_u = |u|
    vandpd  xmm5, xmm5, [rel abs_mask]

    # s = abs_u + a
    vaddsd  xmm5, xmm5, xmm8

    # R = s * inv_dx
    vmulsd  xmm5, xmm5, xmm2

    # max_R = max(max_R, R)
    vmaxsd  xmm3, xmm3, xmm5

    # Advance to next cell
    add     rsi, 56              # 7 * 8 bytes
    dec     rdi
    jnz     .Lloop

.Lend_loop:
    # If max_R == 0 return DBL_MAX
    vucomisd xmm3, [rel zero]
    je      .Lreturn_dbl_max

    # result = cfl / max_R
    vdivsd  xmm0, xmm1, xmm3
    ret

.Lreturn_dbl_max:
    vmovsd  xmm0, [rel dbl_max]
    ret

.size spark_cfldt, .-spark_cfldt
