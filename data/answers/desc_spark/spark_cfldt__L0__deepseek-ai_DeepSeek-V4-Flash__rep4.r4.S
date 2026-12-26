    .text
    .globl spark_cfldt
    .type spark_cfldt, @function

spark_cfldt:
    # rdi = n
    # rsi = q
    # xmm0 = dx
    # xmm1 = cfl

    # Compute inv = 1.0 / dx
    movsd .L_one(%rip), %xmm2
    divsd %xmm0, %xmm2          # xmm2 = inv

    # maxrate = 0.0
    xorpd %xmm3, %xmm3          # xmm3 = maxrate

    # r8 = index i
    xorl %r8d, %r8d
    testq %rdi, %rdi
    jle .L_loop_end

.L_loop_start:
    # Compute pointer to cell data: q + 56*i
    movq %r8, %rcx
    imulq $56, %rcx
    addq %rsi, %rcx             # rcx = q + 56*i

    # Load needed values
    movsd 16(%rcx), %xmm4       # c[VELX]
    movsd 32(%rcx), %xmm5       # c[PRES]
    movsd 40(%rcx), %xmm6       # c[GAMC]
    movsd (%rcx), %xmm7         # c[DENS]

    # Compute |u|
    movsd %xmm4, %xmm0
    andpd .L_abs_mask(%rip), %xmm0

    # Compute gamma * pressure / density
    mulsd %xmm5, %xmm6          # gamma * pressure
    divsd %xmm7, %xmm6          # (gamma * pressure) / density

    # sqrt
    sqrtsd %xmm6, %xmm6

    # rate = (|u| + sqrt(...)) * inv
    addsd %xmm0, %xmm6
    mulsd %xmm2, %xmm6          # rate in xmm6

    # Compare rate* cfl vs maxrate * cfl
    movsd %xmm6, %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    ucomisd %xmm2, %xmm0
    jbe .L_no_update

    movsd %xmm6, %xmm3          # update maxrate

.L_no_update:
    incq %r8
    cmpq %rdi, %r8
    jl .L_loop_start

.L_loop_end:
    # Check if maxrate == 0.0
    xorpd %xmm0, %xmm0
    ucomisd %xmm0, %xmm3
    jne .L_nonzero

    # maxrate == 0.0 -> return DBL_MAX
    movsd .L_dbl_max(%rip), %xmm0
    ret

.L_nonzero:
    movsd %xmm1, %xmm0
    divsd %xmm3, %xmm0
    ret

.L_func_end:
    .size spark_cfldt, .L_func_end - spark_cfldt

    .section .rodata
    .align 8
.L_one:
    .double 1.0
.L_abs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
.L_dbl_max:
    .quad 0x7FEFFFFFFFFFFFFF    # DBL_MAX
