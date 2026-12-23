.globl spark_cfldt
.type spark_cfldt, @function
.text

spark_cfldt:
    # rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl

    # Compute 1.0 / dx
    movsd %xmm0, -8(%rsp)
    movsd -8(%rsp), %xmm2
    movsd .L_one(%rip), %xmm3
    divsd %xmm2, %xmm3             # xmm3 = inv = 1/dx

    # maxrate = 0.0 in xmm4
    xorps %xmm4, %xmm4

    # cfl stored in xmm1 (we keep it in a register)
    # Use xmm8 to hold cfl for convenience
    movapd %xmm1, %xmm8

    # loop index
    xor %r8, %r8

.Lloop:
    cmp %rdi, %r8
    jge .Ldone

    # base pointer + 7*i*8
    mov %rsi, %rax
    mov %r8, %rcx
    imul $7, %rcx, %rcx
    lea (%rax, %rcx, 8), %rax      # rax = q + 7*i

    # load PRES (offset 4), GAMC (offset 5), DENS (offset 0), VELX (offset 1)
    movsd 32(%rax), %xmm5          # c[PRES]
    movsd 40(%rax), %xmm6          # c[GAMC]
    mulsd %xmm5, %xmm6             # GAMC * PRES
    movsd (%rax), %xmm7            # c[DENS]
    divsd %xmm7, %xmm6             # GAMC*PRES / DENS

    # sqrt
    sqrtsd %xmm6, %xmm6            # sqrt(...)

    # |VELX|
    movsd 8(%rax), %xmm7
    andpd .L_absmask(%rip), %xmm7

    addsd %xmm6, %xmm7             # u + sqrt(...)

    # rate = (u + sqrt(...)) * inv
    mulsd %xmm3, %xmm7

    # compare rate * cfl > maxrate * cfl
    # We maintain maxrate in xmm4, so simply compare rate and maxrate
    # because cfl > 0, we can just compare rate > maxrate
    ucomisd %xmm4, %xmm7           # compares rate vs maxrate
    jbe .Lskip                     # if rate <= maxrate, skip update
    movapd %xmm7, %xmm4            # maxrate = rate

.Lskip:
    inc %r8
    jmp .Lloop

.Ldone:
    # if maxrate != 0.0 return cfl / maxrate else DBL_MAX
    xorpd %xmm6, %xmm6
    ucomisd %xmm4, %xmm6
    je .Lreturn_inf

    # return cfl / maxrate
    movapd %xmm8, %xmm0
    divsd %xmm4, %xmm0
    ret

.Lreturn_inf:
    movsd .L_dblmax(%rip), %xmm0
    ret

.section .rodata
.align 16
.L_one:
    .double 1.0
.L_absmask:
    .quad 0x7FFFFFFFFFFFFFFF
.L_dblmax:
    .double 1.7976931348623157e+308

.size spark_cfldt, .-spark_cfldt
