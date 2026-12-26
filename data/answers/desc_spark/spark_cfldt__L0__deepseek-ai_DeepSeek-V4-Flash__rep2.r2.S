    .text
    .globl spark_cfldt
    .type spark_cfldt, @function

spark_cfldt:
    # Arguments:
    #   rdi: long n
    #   rsi: const double *q
    #   xmm0: double dx
    #   xmm1: double cfl

    # Save callee-saved registers
    pushq %rbx
    pushq %r12

    # Compute inv = 1.0 / dx
    movsd .Lone(%rip), %xmm8    # 1.0
    divsd %xmm0, %xmm8          # 1.0 / dx -> xmm8

    xorpd %xmm9, %xmm9          # maxrate = 0.0
    testq %rdi, %rdi
    jle .Ldone                  # if n <= 0, skip loop

    # Loop setup
    xorq %rcx, %rcx             # i = 0
    movq %rsi, %rdx             # ptr = q
    movq %rdi, %rbx             # rbx = n

.Lloop:
    # Load needed values for this cell
    movsd (%rdx), %xmm0         # DENS = q[0]
    movsd 8(%rdx), %xmm1        # VELX = q[1]
    movsd 32(%rdx), %xmm2       # PRES = q[4]
    movsd 40(%rdx), %xmm3       # GAMC = q[5]

    # u = |VELX|
    movapd %xmm1, %xmm4
    andpd .Labsmask(%rip), %xmm4    # clear sign bit

    # Compute c = sqrt(GAMC * PRES / DENS)
    mulsd %xmm3, %xmm2         # GAMC * PRES
    divsd %xmm0, %xmm2         # / DENS
    sqrtsd %xmm2, %xmm5        # sqrt

    # rate = (u + c) * inv
    addsd %xmm4, %xmm5         # u + c
    mulsd %xmm8, %xmm5         # * inv

    # maxrate = max(maxrate, rate)
    comisd %xmm9, %xmm5
    jbe .Lskip
    movsd %xmm5, %xmm9

.Lskip:
    # Advance to next cell
    addq $56, %rdx
    incq %rcx
    cmpq %rbx, %rcx
    jl .Lloop

.Ldone:
    # Check if maxrate == 0.0
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm9
    jne .Lnonzero

    # maxrate == 0: return DBL_MAX
    movsd .Ldblmax(%rip), %xmm0
    jmp .Lfinish

.Lnonzero:
    # return cfl / maxrate
    movsd %xmm1, %xmm0        # cfl
    divsd %xmm9, %xmm0       # / maxrate

.Lfinish:
    popq %r12
    popq %rbx
    ret

    .section .rodata
    .align 16
.Lone:
    .double 1.0
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
.Ldblmax:
    .double 1.7976931348623157e308

    .text
    .size spark_cfldt, .-spark_cfldt
