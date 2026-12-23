.section .rodata
.align 16
.LC_one:        .double 1.0
.LC_mask:       .quad   0x7FFFFFFFFFFFFFFF   # sign-bit mask for |x|
.LC_dblmax:     .double 1.7976931348623157e+308

.section .text
.globl  spark_cfldt
.type   spark_cfldt, @function
spark_cfldt:
    # RDI = n, RSI = q, XMM0 = dx, XMM1 = cfl
    # Compute lambda = 1/dx
    movsd   .LC_one(%rip), %xmm5        # xmm5 = 1.0
    divsd   %xmm0, %xmm5                # xmm5 = lambda = 1/dx

    movapd  %xmm1, %xmm4                # xmm4 = cfl
    xorpd   %xmm2, %xmm2                # xmm2 = Rstar = 0

    movq    .LC_mask(%rip), %xmm7       # xmm7 = absolute-value mask (low 64 bits)

    mov     %rdi, %rcx                  # rcx = loop counter n
    test    %rcx, %rcx
    jz      .Lend_loop                  # n >= 1 per spec, but safe guard

    .p2align 4
.Lloop:
    # Load rho, u, p, gamma for current cell (7 doubles per cell, 56 bytes)
    movsd   (%rsi), %xmm0               # rho
    movsd   8(%rsi), %xmm1              # u
    movsd   32(%rsi), %xmm3             # p
    movsd   40(%rsi), %xmm6             # gamma

    # a2 = gamma * p / rho
    mulsd   %xmm3, %xmm6                # gamma * p
    divsd   %xmm0, %xmm6                # a2

    # s = |u| + sqrt(a2)
    andpd   %xmm7, %xmm1                # |u|
    sqrtsd  %xmm6, %xmm6                # sqrt(a2)
    addsd   %xmm6, %xmm1                # s

    # R = s * lambda
    mulsd   %xmm5, %xmm1                # R

    # Rstar = max(Rstar, R)
    maxsd   %xmm1, %xmm2

    # Next cell
    addq    $56, %rsi                   # stride = 7 * 8
    decq    %rcx
    jnz     .Lloop

.Lend_loop:
    # If Rstar == 0 return DBL_MAX else return cfl / Rstar
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm2
    je      .Lreturn_max

    divsd   %xmm2, %xmm4                # cfl / Rstar
    movapd  %xmm4, %xmm0
    ret

.Lreturn_max:
    movsd   .LC_dblmax(%rip), %xmm0
    ret

.size   spark_cfldt, .-spark_cfldt
