    .text
    .globl spark_cfldt
    .type spark_cfldt, @function

spark_cfldt:
    # Arguments:
    #   rdi: long n
    #   rsi: const double *q
    #   xmm0: double dx
    #   xmm1: double cfl

    # Save callee-saved registers (if needed)
    pushq %rbx
    pushq %rbp
    pushq %r12

    # Initialize variables
    movsd %xmm0, %xmm8          # inv = 1.0 / dx
    movsd .Lone(%rip), %xmm9    # load 1.0
    divsd %xmm0, %xmm9          # 1.0 / dx -> xmm9
    movsd %xmm9, %xmm8          # inv = xmm9

    xorpd %xmm10, %xmm10        # maxrate = 0.0
    movq %rdi, %rbx             # rbx = n
    testq %rbx, %rbx
    jle .Ldone                  # if n <= 0, jump to done (shouldn't happen due to constraint)

    xorq %rcx, %rcx             # loop counter i = 0
    movq %rsi, %rdx             # pointer q in rdx

.Lloop:
    # Load 7 doubles for current cell (i)
    movapd (%rdx), %xmm0       # q[0] q[1]
    movapd 16(%rdx), %xmm2     # q[2] q[3]
    movapd 32(%rdx), %xmm4     # q[4] q[5]
    movsd 48(%rdx), %xmm6      # q[6] (RHOE)

    # Extract needed values:
    # DENS = q[0] in xmm0[0]
    # VELX = q[1] in xmm1[0] (temporarily use xmm1)
    # PRES = q[4] in xmm4[0]
    # GAMC = q[5] in xmm5[0]

    movapd %xmm2, %xmm1       # xmm1 = q[2..3]
    movsd (%rdx), %xmm0       # DENS
    movsd 8(%rdx), %xmm1      # VELX
    movsd 32(%rdx), %xmm4     # PRES
    movsd 40(%rdx), %xmm5     # GAMC

    # u = |VELX|
    movsd %xmm1, %xmm7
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
    jbe .Lskip                # if rate <= maxrate, skip
    movsd %xmm6, %xmm10       # update maxrate

.Lskip:
    # Advance to next cell
    addq $56, %rdx            # 7 doubles = 56 bytes
    incq %rcx
    cmpq %rbx, %rcx
    jl .Lloop

.Ldone:
    # Check if maxrate == 0.0
    xorpd %xmm0, %xmm0        # zero
    comisd %xmm0, %xmm10
    jne .Lnonzero

    # maxrate == 0: return DBL_MAX
    movsd .Ldblmax(%rip), %xmm0
    jmp .Lfinish

.Lnonzero:
    # return cfl / maxrate
    movsd %xmm1, %xmm0        # cfl
    divsd %xmm10, %xmm0       # cfl / maxrate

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
    .size spark_cfldt, .-spark_cfldt
