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
    pushq %rbp
    pushq %r12

    # Initialize constants
    movsd %xmm0, %xmm8          # inv = 1.0 / dx (will compute)
    movsd .Lone(%rip), %xmm9    # 1.0
    divsd %xmm0, %xmm9          # 1.0 / dx -> xmm9
    movsd %xmm9, %xmm8          # inv = xmm9

    xorpd %xmm10, %xmm10        # maxrate = 0.0
    movq %rdi, %rbx             # rbx = n
    testq %rbx, %rbx
    jle .Ldone                  # if n <= 0, skip loop

    # Loop setup
    xorq %rcx, %rcx             # i = 0
    movq %rsi, %rdx             # ptr = q

.Lloop:
    # Load needed values for this cell
    movsd (%rdx), %xmm0         # DENS = q[0]
    movsd 8(%rdx), %xmm1        # VELX = q[1]
    movsd 32(%rdx), %xmm4       # PRES = q[4]
    movsd 40(%rdx), %xmm5       # GAMC = q[5]

    # u = |VELX|
    movapd %xmm1, %xmm7
    andpd .Labsmask(%rip), %xmm7    # clear sign bit

    # Compute c = sqrt(GAMC * PRES / DENS)
    mulsd %xmm5, %xmm4         # GAMC * PRES
    divsd %xmm0, %xmm4         # / DENS
    sqrtsd %xmm4, %xmm6        # sqrt

    # rate = (u + c) * inv
    addsd %xmm7, %xmm6         # u + c
    mulsd %xmm8, %xmm6         # * inv

    # maxrate = max(maxrate, rate)
    comisd %xmm10, %xmm6
    jbe .Lskip
    movsd %xmm6, %xmm10

.Lskip:
    # Advance to next cell
    addq $56, %rdx
    incq %rcx
    cmpq %rbx, %rcx
    jl .Lloop

.Ldone:
    # Check if maxrate == 0.0
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm10
    jne .Lnonzero

    # maxrate == 0: return DBL_MAX
    movsd .Ldblmax(%rip), %xmm0
    jmp .Lfinish

.Lnonzero:
    # return cfl / maxrate
    movsd %xmm1, %xmm0        # cfl
    divsd %xmm10, %xmm0       # / maxrate

.Lfinish:
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .section .rodata
    .align 8
.Lone:
    .double 1.0
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
.Ldblmax:
    .double 1.7976931348623157e308

    # Add size directive after all data
    .text
    .size spark_cfldt, .-spark_cfldt
