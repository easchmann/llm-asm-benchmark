    .text
    .globl spark_cfldt
    .type spark_cfldt, @function

spark_cfldt:
    # Function arguments:
    # rdi = n (long)
    # rsi = q (const double*)
    # xmm0 = dx (double)
    # xmm1 = cfl (double)

    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Compute inv = 1.0 / dx
    movsd %xmm0, %xmm2
    movsd .L_one(%rip), %xmm0
    divsd %xmm2, %xmm0
    movsd %xmm0, -8(%rsp)         # store inv

    # maxrate = 0.0
    xorpd %xmm3, %xmm3            # xmm3 = maxrate

    # r8 = index i
    xorl %r8d, %r8d
    testq %rdi, %rdi
    jle .L_loop_end

.L_loop_start:
    # Compute pointer to cell data
    leaq (%rsi,%r8,8), %rax       # q + 8*i
    leaq (%rax,%rax,2), %rax      # multiply by 3 -> q + 24*i
    addq %rsi, %rax               # rax = q + 7*i (since 24*i = 7*i * 8? No, wait: 7*i doubles = 56*i bytes; 24*i = 8*3*i, not correct. Let's fix.)

    # Correct: 7*doubles per cell, so offset = 56*i bytes
    # r8 = i, scale by 56
    movq %r8, %rcx
    imulq $56, %rcx
    addq %rsi, %rcx               # rcx = q + 56*i

    # Load needed values
    movsd 16(%rcx), %xmm4         # c[VELX]   (offset 2*8=16)
    movsd 32(%rcx), %xmm5         # c[PRES]   (offset 4*8=32)
    movsd 40(%rcx), %xmm6         # c[GAMC]   (offset 5*8=40)
    movsd (%rcx), %xmm7           # c[DENS]   (offset 0)

    # Compute |u|
    movsd %xmm4, %xmm0
    andpd .L_abs_mask(%rip), %xmm0

    # Compute gamma * pressure / density
    mulsd %xmm5, %xmm6            # gamma * pressure
    divsd %xmm7, %xmm6            # (gamma * pressure) / density

    # Compute sqrt
    sqrtsd %xmm6, %xmm6

    # rate = (|u| + sqrt(...)) * inv
    addsd %xmm0, %xmm6
    mulsd -8(%rsp), %xmm6

    # Compare with maxrate
    movsd %xmm6, %xmm0
    mulsd %xmm1, %xmm0            # rate * cfl
    movsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2            # maxrate * cfl
    ucomisd %xmm2, %xmm0
    jbe .L_no_update

    movsd %xmm6, %xmm3            # update maxrate

.L_no_update:
    incq %r8
    cmpq %rdi, %r8
    jl .L_loop_start

.L_loop_end:
    # Check if maxrate == 0.0
    xorpd %xmm0, %xmm0
    ucomisd %xmm0, %xmm3
    jne .L_nonzero

    # maxrate == 0.0, return DBL_MAX
    movsd .L_dbl_max(%rip), %xmm0
    jmp .L_epilogue

.L_nonzero:
    # return cfl / maxrate
    movsd %xmm1, %xmm0
    divsd %xmm3, %xmm0

.L_epilogue:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .section .rodata
    .align 8
.L_one:
    .double 1.0
.L_abs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
.L_dbl_max:
    .quad 0x7FEFFFFFFFFFFFFF    # DBL_MAX as bits

    .size spark_cfldt, .-spark_cfldt
