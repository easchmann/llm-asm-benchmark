.section .rodata
.align 16
abs_mask:
    .quad 0x7FFFFFFFFFFFFFFF      # mask to clear sign bit (absolute value)
one:
    .quad 0x3FF0000000000000      # 1.0 as double
dbl_max:
    .quad 0x7FEFFFFFFFFFFFFF      # DBL_MAX

.section .text
.globl spark_cfldt
.type spark_cfldt, @function
spark_cfldt:
    # rdi = n (long)
    # rsi = q (const double*)
    # xmm0 = dx (double)
    # xmm1 = cfl (double)

    # Load constants and prepare invariants
    movsd   one(%rip), %xmm3          # xmm3 = 1.0
    divsd   %xmm0, %xmm3              # xmm3 = 1.0 / dx  (inv_dx)
    movapd  %xmm1, %xmm4              # xmm4 = cfl (save for return)
    movsd   abs_mask(%rip), %xmm5     # xmm5 = abs mask
    xorpd   %xmm6, %xmm6              # xmm6 = maxrate = 0.0

    mov     %rdi, %rcx                # rcx = n
    mov     %rsi, %r8                 # r8 = q (running pointer)
    test    %rcx, %rcx
    jz      .Lend_loop                # n >= 1 per spec, but safe

.Lloop:
    # Load cell components (stride 56 bytes = 7*8)
    # rho at offset 0, u at 8, p at 32, gamma at 40
    movsd   (%r8), %xmm0              # rho
    movsd   8(%r8), %xmm1             # u (x-velocity)
    movsd   32(%r8), %xmm2            # p (pressure)
    movsd   40(%r8), %xmm7            # gamma

    # abs_u = |u|
    andpd   %xmm5, %xmm1              # xmm1 = abs_u (low 64 bits)

    # temp = gamma * p / rho
    mulsd   %xmm2, %xmm7              # xmm7 = gamma * p
    divsd   %xmm0, %xmm7              # xmm7 = gamma * p / rho

    # sqrt_temp = sqrt(temp)
    sqrtsd  %xmm7, %xmm7              # xmm7 = sqrt(gamma*p/rho)

    # rate = (abs_u + sqrt_temp) * inv_dx
    addsd   %xmm7, %xmm1              # xmm1 = abs_u + sqrt_temp
    mulsd   %xmm3, %xmm1              # xmm1 = rate

    # maxrate = max(maxrate, rate)
    maxsd   %xmm1, %xmm6              # xmm6 = max(xmm6, xmm1)

    # Next cell
    addq    $56, %r8
    decq    %rcx
    jnz     .Lloop

.Lend_loop:
    # If maxrate == 0 return DBL_MAX else return cfl / maxrate
    xorpd   %xmm0, %xmm0              # xmm0 = 0.0
    ucomisd %xmm6, %xmm0              # compare maxrate with 0
    jbe     .Lreturn_dbl_max          # maxrate <= 0 (only 0 possible per spec)

    divsd   %xmm6, %xmm4              # xmm4 = cfl / maxrate
    movapd  %xmm4, %xmm0              # return value in xmm0
    ret

.Lreturn_dbl_max:
    movsd   dbl_max(%rip), %xmm0
    ret

.size spark_cfldt, .-spark_cfldt
