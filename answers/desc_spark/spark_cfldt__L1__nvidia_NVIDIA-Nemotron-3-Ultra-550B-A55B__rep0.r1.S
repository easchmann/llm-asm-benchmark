.section .rodata
.align 16
abs_mask:
    .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF   # mask for absolute value (clear sign bit)
dbl_max:
    .quad 0x7FEFFFFFFFFFFFFF                       # DBL_MAX
one:
    .quad 0x3FF0000000000000                       # 1.0

.section .text
.global spark_cfldt
.type spark_cfldt, @function
spark_cfldt:
    # rdi = n (long)
    # rsi = q (const double*)
    # xmm0 = dx (double)
    # xmm1 = cfl (double)

    # Compute inv_dx = 1.0 / dx
    vmovsd  one(%rip), %xmm2        # xmm2 = 1.0
    vdivsd  %xmm0, %xmm2, %xmm2     # xmm2 = inv_dx

    # Save cfl for later division (use vmovapd for register-register move)
    vmovapd %xmm1, %xmm7            # xmm7 = cfl

    # Initialize maxrate = 0.0
    vxorpd  %xmm3, %xmm3, %xmm3     # xmm3 = maxrate

    # Load absolute value mask (128-bit)
    vmovdqa abs_mask(%rip), %xmm5   # xmm5 = mask for |u|

    # Loop counter
    movq    %rdi, %rcx              # rcx = n
    testq   %rcx, %rcx
    jz      .Lend_loop

    # Byte offset (7 doubles = 56 bytes per cell)
    xorq    %rax, %rax

.Lloop:
    # Load rho, u, p, gamma for current cell
    vmovsd  (%rsi, %rax), %xmm0          # rho = q[7*i + 0]
    vmovsd  8(%rsi, %rax), %xmm1         # u   = q[7*i + 1]
    vmovsd  32(%rsi, %rax), %xmm4        # p   = q[7*i + 4]
    vmovsd  40(%rsi, %rax), %xmm6        # gamma = q[7*i + 5]

    # |u|
    vandpd  %xmm5, %xmm1, %xmm1          # xmm1 = |u|

    # gamma * p
    vmulsd  %xmm4, %xmm6, %xmm6          # xmm6 = gamma * p

    # (gamma * p) / rho
    vdivsd  %xmm0, %xmm6, %xmm6          # xmm6 = gamma*p / rho

    # sqrt(gamma * p / rho)
    vsqrtsd %xmm6, %xmm6, %xmm6          # xmm6 = sqrt(...)

    # |u| + sqrt(...)
    vaddsd  %xmm1, %xmm6, %xmm6          # xmm6 = |u| + sqrt

    # rate = (|u| + sqrt) * inv_dx
    vmulsd  %xmm2, %xmm6, %xmm6          # xmm6 = rate

    # maxrate = max(maxrate, rate)
    vmaxsd  %xmm6, %xmm3, %xmm3          # xmm3 = max(maxrate, rate)

    # Next cell
    addq    $56, %rax
    decq    %rcx
    jnz     .Lloop

.Lend_loop:
    # If maxrate == 0 return DBL_MAX, else return cfl / maxrate
    vxorpd  %xmm0, %xmm0, %xmm0          # xmm0 = 0.0
    vucomisd %xmm3, %xmm0                # compare maxrate with 0
    je      .Lzero

    # Non-zero maxrate: return cfl / maxrate
    vdivsd  %xmm3, %xmm7, %xmm0          # xmm0 = cfl / maxrate
    ret

.Lzero:
    # maxrate == 0: return DBL_MAX
    vmovsd  dbl_max(%rip), %xmm0
    ret

.size spark_cfldt, .-spark_cfldt
