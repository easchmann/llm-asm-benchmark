.section .rodata
    .align 16
abs_mask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff  # 128-bit mask for absolute value (clear sign bit)
dbl_max:
    .quad 0x7fefffffffffffff                      # DBL_MAX
one:
    .quad 0x3ff0000000000000                      # 1.0

.section .text
    .globl spark_cfldt
    .type spark_cfldt, @function
spark_cfldt:
    # rdi = n (long), rsi = q (const double*), xmm0 = dx, xmm1 = cfl
    movq    %rdi, %rcx            # rcx = n (loop counter)
    testq   %rcx, %rcx
    jz      .Lreturn_dblmax       # n >= 1 per spec, but handle safely

    # Save cfl to stack (8 bytes) to avoid using callee-saved XMM6/XMM7
    subq    $8, %rsp
    vmovsd  %xmm1, (%rsp)         # stack[0] = cfl

    # Compute 1/dx
    vmovapd %xmm0, %xmm5          # xmm5 = dx
    vmovsd  one(%rip), %xmm1      # xmm1 = 1.0
    vdivsd  %xmm5, %xmm1, %xmm5   # xmm5 = 1.0 / dx

    # maxrate = 0.0
    vxorpd  %xmm4, %xmm4, %xmm4   # xmm4 = maxrate

.Lloop:
    # Load cell data: rho, ux, p, gamma (offsets 0, 8, 32, 40)
    vmovsd  (%rsi), %xmm0         # rho
    vmovsd  8(%rsi), %xmm1        # ux
    vmovsd  32(%rsi), %xmm2       # p
    vmovsd  40(%rsi), %xmm3       # gamma

    # |ux|
    vandpd  abs_mask(%rip), %xmm1, %xmm1

    # sqrt(gamma * p / rho)
    vmulsd  %xmm3, %xmm2, %xmm2   # gamma * p
    vdivsd  %xmm0, %xmm2, %xmm2   # (gamma * p) / rho
    vsqrtsd %xmm2, %xmm2, %xmm2   # sqrt(...)

    # |ux| + sqrt
    vaddsd  %xmm1, %xmm2, %xmm1

    # rate = (|ux| + sqrt) * (1/dx)
    vmulsd  %xmm5, %xmm1, %xmm1

    # maxrate = max(maxrate, rate)
    vmaxsd  %xmm4, %xmm1, %xmm4

    addq    $56, %rsi             # advance to next cell (7 * 8 bytes)
    decq    %rcx
    jnz     .Lloop

    # Check if maxrate == 0
    vxorpd  %xmm0, %xmm0, %xmm0   # xmm0 = 0.0
    vucomisd %xmm4, %xmm0         # compare maxrate with 0
    je      .Lreturn_dblmax       # if maxrate == 0, return DBL_MAX

    # return cfl / maxrate
    vmovsd  (%rsp), %xmm1         # reload cfl
    vdivsd  %xmm4, %xmm1, %xmm0   # xmm0 = cfl / maxrate
    addq    $8, %rsp
    ret

.Lreturn_dblmax:
    addq    $8, %rsp              # restore stack
    vmovsd  dbl_max(%rip), %xmm0  # return DBL_MAX
    ret

    .size spark_cfldt, .-spark_cfldt
