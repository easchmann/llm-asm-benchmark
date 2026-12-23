.section .rodata
.align 16
.Lsign_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.Lone:
    .quad 0x3ff0000000000000          # 1.0 as double
.Ldbl_max:
    .quad 0x7fefffffffffffff          # DBL_MAX

.text
.globl spark_cfldt
.type spark_cfldt, @function
spark_cfldt:
    # rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
    # Compute end pointer = q + n*56
    mov     %rdi, %r9
    imul    $56, %r9, %r9             # r9 = n * 56
    add     %rsi, %r9                 # r9 = end_ptr
    mov     %rsi, %r8                 # r8 = current_ptr

    # Load constants
    movapd  .Lsign_mask(%rip), %xmm3  # sign mask for absolute value
    movsd   .Lone(%rip), %xmm0        # 1.0
    divsd   %xmm0, %xmm0              # xmm0 = 1.0 / dx (inv_dx)
    movsd   %xmm0, %xmm4              # xmm4 = inv_dx
    movsd   %xmm1, %xmm5              # xmm5 = cfl
    xorpd   %xmm2, %xmm2              # xmm2 = maxrate = 0

.Lloop:
    # Load rho, u, p, gamma
    movsd   (%r8), %xmm0              # rho
    movsd   8(%r8), %xmm1             # u
    movsd   32(%r8), %xmm6            # p
    movsd   40(%r8), %xmm7            # gamma

    # |u|
    andpd   %xmm3, %xmm1

    # gamma * p
    mulsd   %xmm6, %xmm7

    # gamma * p / rho
    divsd   %xmm0, %xmm7

    # sqrt(gamma * p / rho)
    sqrtsd  %xmm7, %xmm7

    # rate = (|u| + sqrt) * inv_dx
    addsd   %xmm1, %xmm7
    mulsd   %xmm4, %xmm7

    # maxrate = max(maxrate, rate)
    maxsd   %xmm7, %xmm2

    # Next cell
    add     $56, %r8
    cmp     %r8, %r9
    jne     .Lloop

    # Check if maxrate == 0
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm2
    je      .Lreturn_dbl_max

    # Return cfl / maxrate
    divsd   %xmm2, %xmm5
    movsd   %xmm5, %xmm0
    ret

.Lreturn_dbl_max:
    movsd   .Ldbl_max(%rip), %xmm0
    ret

.size spark_cfldt, .-spark_cfldt
