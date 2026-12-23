# double spark_cfldt(long n, const double *q, double dx, double cfl)
# System V ABI: rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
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
    vmovsd  .Lone(%rip), %xmm4
    vdivsd  %xmm0, %xmm4, %xmm4      # xmm4 = 1.0 / dx

    # xmm3 = running maximum rate, start at 0
    vxorpd  %xmm3, %xmm3, %xmm3

    # xmm2 = 0.0 (used for the zero test at the end)
    vxorpd  %xmm2, %xmm2, %xmm2

    # rcx = loop counter
    movq    %rdi, %rcx
    testq   %rcx, %rcx
    jz      .Ldone

.Lloop:
    # rho = q[0], vx = q[1]... wait: state order is
    #   rho=q[0], vx=q[1], vy=q[2], vz=q[3], p=q[4], gamma=q[5], u=q[6]
    # so offsets within a cell: rho at 0, vx at 8, p at 32, gamma at 40
    vmovsd  (%rsi), %xmm0            # rho
    vmovsd  8(%rsi), %xmm6           # vx
    vmovsd  32(%rsi), %xmm7          # p
    vmovsd  40(%rsi), %xmm8          # gamma

    # |vx|
    vandpd  .Labsmask(%rip), %xmm6, %xmm6

    # sqrt(gamma * p / rho)
    vmulsd  %xmm8, %xmm7, %xmm7      # p * gamma
    vdivsd  %xmm0, %xmm7, %xmm7      # (p*gamma) / rho
    vsqrtsd %xmm7, %xmm7, %xmm7      # sound speed

    vaddsd  %xmm7, %xmm6, %xmm6      # |vx| + c_s
    vmulsd  %xmm4, %xmm6, %xmm6      # rate = sum * (1/dx)

    vmaxsd  %xmm6, %xmm3, %xmm3      # max = max(max, rate)

    addq    $56, %rsi                # next cell (7 doubles)
    subq    $1, %rcx
    jnz     .Lloop

.Ldone:
    # If max rate == 0 -> return DBL_MAX, else cfl / max
    vucomisd %xmm2, %xmm3            # compare max with 0.0
    jne     .Ldiv                    # max != 0
    jp      .Ldiv                    # unordered (shouldn't happen), be safe
    vmovsd  .Ldblmax(%rip), %xmm0    # return DBL_MAX
    ret
.Ldiv:
    vdivsd  %xmm3, %xmm1, %xmm0      # cfl / max_rate
    ret
    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 8
.Lone:
    .double 1.0
.Ldblmax:
    .double 1.7976931348623157e308   # DBL_MAX = 0x7FEFFFFFFFFFFFFF
.Labsmask:
    .quad 0x7fffffffffffffff         # mask to clear sign bit (|x|)
