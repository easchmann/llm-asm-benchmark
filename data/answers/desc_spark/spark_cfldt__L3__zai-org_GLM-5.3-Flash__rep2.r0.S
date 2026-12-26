# double spark_cfldt(long n, const double *q, double dx, double cfl)
# rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
#
# Per cell i:
#   rate_i = (|vx_i| + sqrt(gamma_i * p_i / rho_i)) * (1/dx)
# Track the maximum rate over all cells; result = cfl / maxrate,
# or DBL_MAX if maxrate == 0.

    .text
    .globl spark_cfldt
    .type  spark_cfldt, @function
spark_cfldt:
    # xmm4 = 1.0 / dx  (computed once)
    vmovsd  xmm4, [rip+.Lone]
    vdivsd  xmm4, xmm4, xmm0        # xmm4 = 1.0 / dx

    # xmm3 = running maximum rate, start at 0
    vxorpd  xmm3, xmm3, xmm3

    # xmm2 = 0.0 (used for the zero test at the end)
    vxorpd  xmm2, xmm2, xmm2

    # rcx = loop counter
    mov     rcx, rdi
    test    rcx, rcx
    jz      .Ldone

.Lloop:
    # rho = q[0], vx = q[1], p = q[5], gamma = q[6]
    vmovsd  xmm0, [rsi]             # rho
    vmovsd  xmm6, [rsi+8]           # vx
    vmovsd  xmm7, [rsi+40]          # p
    vmovsd  xmm8, [rsi+48]          # gamma

    # |vx|
    vandpd  xmm6, xmm6, [rip+.Labsmask]

    # sqrt(gamma * p / rho)
    vmulsd  xmm7, xmm7, xmm8        # p * gamma
    vdivsd  xmm7, xmm7, xmm0        # (p*gamma) / rho
    vsqrtsd xmm7, xmm7              # sound speed

    vaddsd  xmm6, xmm6, xmm7        # |vx| + c_s
    vmulsd  xmm6, xmm6, xmm4        # rate = sum * (1/dx)

    vmaxsd  xmm3, xmm3, xmm6        # max = max(max, rate)

    add     rsi, 56                 # next cell (7 doubles)
    sub     rcx, 1
    jnz     .Lloop

.Ldone:
    # If max rate == 0 -> return DBL_MAX, else cfl / max
    vucomisd xmm3, xmm2             # compare max with 0.0
    jne     .Ldiv                   # max != 0
    jp      .Ldiv                   # unordered shouldn't happen, be safe
    vmovsd  xmm0, [rip+.Ldblmax]    # return DBL_MAX
    ret
.Ldiv:
    vdivsd  xmm0, xmm1, xmm3        # cfl / max_rate
    ret
    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 8
.Lone:
    .double 1.0
.Ldblmax:
    .double 1.7976931348623157e308  # DBL_MAX = 0x7FEFFFFFFFFFFFFF
.Labsmask:
    .quad 0x7fffffffffffffff        # mask to clear sign bit (|x|)
