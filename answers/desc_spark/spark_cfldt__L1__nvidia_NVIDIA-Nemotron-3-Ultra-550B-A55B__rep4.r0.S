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
    # rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
    mov     rcx, rdi            # rcx = n
    test    rcx, rcx
    jz      .Lreturn_dblmax     # n >= 1 per spec, but safe

    vmovsd  xmm6, xmm1          # save cfl in xmm6
    vmovsd  xmm5, xmm0          # dx
    vdivsd  xmm5, [rel one], xmm5   # xmm5 = 1/dx

    vxorpd  xmm4, xmm4, xmm4    # maxrate = 0.0

.Lloop:
    # Load cell data: rho, ux, p, gamma
    vmovsd  xmm0, [rsi]         # rho
    vmovsd  xmm1, [rsi+8]       # ux
    vmovsd  xmm2, [rsi+32]      # p
    vmovsd  xmm3, [rsi+40]      # gamma

    # |u|
    vandpd  xmm1, xmm1, [rel abs_mask]

    # sqrt(gamma * p / rho)
    vmulsd  xmm2, xmm3, xmm2    # gamma * p
    vdivsd  xmm2, xmm2, xmm0    # (gamma * p) / rho
    vsqrtsd xmm2, xmm2, xmm2    # sqrt(...)

    # |u| + sqrt
    vaddsd  xmm1, xmm1, xmm2

    # rate = (|u| + sqrt) * (1/dx)
    vmulsd  xmm1, xmm1, xmm5

    # maxrate = max(maxrate, rate)
    vmaxsd  xmm4, xmm4, xmm1

    add     rsi, 56             # next cell (7*8)
    dec     rcx
    jnz     .Lloop

    # Check if maxrate == 0
    vxorpd  xmm0, xmm0, xmm0
    vucomisd xmm4, xmm0
    je      .Lreturn_dblmax

    # return cfl / maxrate
    vdivsd  xmm0, xmm6, xmm4
    ret

.Lreturn_dblmax:
    vmovsd  xmm0, [rel dbl_max]
    ret

    .size spark_cfldt, .-spark_cfldt
