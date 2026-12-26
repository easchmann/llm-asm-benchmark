.section .rodata
    .align 16
abs_mask:
    .quad 0x7fffffffffffffff
dbl_max:
    .quad 0x7fefffffffffffff
one:
    .quad 0x3ff0000000000000

.section .text
    .globl spark_cfldt
    .type spark_cfldt, @function
spark_cfldt:
    # rdi = n (long), rsi = q (const double*), xmm0 = dx, xmm1 = cfl
    movq    %rdi, %rcx            # rcx = n
    testq   %rcx, %rcx
    jz      .Lreturn_dblmax       # n >= 1 per spec, but safe

    vmovapd %xmm1, %xmm6          # save cfl in xmm6
    vmovapd %xmm0, %xmm5          # dx
    vdivsd  %xmm5, one(%rip), %xmm5   # xmm5 = 1/dx

    vxorpd  %xmm4, %xmm4, %xmm4   # maxrate = 0.0

.Lloop:
    # Load cell data: rho, ux, p, gamma
    vmovsd  (%rsi), %xmm0         # rho (offset 0)
    vmovsd  8(%rsi), %xmm1        # ux  (offset 8)
    vmovsd  32(%rsi), %xmm2       # p   (offset 4*8=32)
    vmovsd  40(%rsi), %xmm3       # gamma (offset 5*8=40)

    # |u|
    vandpd  abs_mask(%rip), %xmm1, %xmm1

    # sqrt(gamma * p / rho)
    vmulsd  %xmm3, %xmm2, %xmm2   # gamma * p
    vdivsd  %xmm0, %xmm2, %xmm2   # (gamma * p) / rho
    vsqrtsd %xmm2, %xmm2, %xmm2   # sqrt(...)

    # |u| + sqrt
    vaddsd  %xmm1, %xmm2, %xmm1

    # rate = (|u| + sqrt) * (1/dx)
    vmulsd  %xmm5, %xmm1, %xmm1

    # maxrate = max(maxrate, rate)
    vmaxsd  %xmm4, %xmm1, %xmm4

    addq    $56, %rsi             # next cell (7*8)
    decq    %rcx
    jnz     .Lloop

    # Check if maxrate == 0
    vxorpd  %xmm0, %xmm0, %xmm0
    vucomisd %xmm4, %xmm0
    je      .Lreturn_dblmax

    # return cfl / maxrate
    vdivsd  %xmm4, %xmm6, %xmm0
    ret

.Lreturn_dblmax:
    vmovsd  dbl_max(%rip), %xmm0
    ret

    .size spark_cfldt, .-spark_cfldt
