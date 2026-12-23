.text
.globl spark_cfldt
.type spark_cfldt, @function

spark_cfldt:
    # Arguments:
    #   rdi = n (long)
    #   rsi = q (const double*)
    #   xmm0 = dx (double)
    #   xmm1 = cfl (double)
    #
    # Returns:
    #   xmm0 = result

    # Save registers we use
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    # Compute 1/dx in xmm2
    movsd %xmm0, %xmm2
    movsd .L_one(%rip), %xmm3
    divsd %xmm2, %xmm3          # xmm3 = 1/dx

    # Initialize maxrate = 0.0 in xmm4
    xorps %xmm4, %xmm4

    # Loop counter and pointer setup
    movq %rdi, %rcx             # rcx = n
    movq %rsi, %r8              # r8 = q

    # Register to hold gamma, pressure, density, etc.
    # We'll use xmm5-xmm8 for temporary values

.Lloop:
    testq %rcx, %rcx
    jz .Ldone

    # Load cell data: q[7*i]
    # Index i = (n - rcx), i*7*8 = i*56
    movq %rcx, %rax
    negq %rax
    addq %rdi, %rax             # rax = n - rcx = i
    imulq $56, %rax, %rax       # rax = i * 56 (7 doubles * 8 bytes)
    addq %r8, %rax              # rax = pointer to cell i

    # Load density: q[7*i+0] -> xmm5
    movsd (%rax), %xmm5         # rho

    # Load x-velocity: q[7*i+1] -> xmm6
    movsd 8(%rax), %xmm6        # u

    # Load pressure: q[7*i+4] -> xmm7
    movsd 32(%rax), %xmm7       # p

    # Load gamma: q[7*i+5] -> xmm8
    movsd 40(%rax), %xmm8       # gamma

    # Compute sqrt(gamma * p / rho)
    mulsd %xmm7, %xmm8          # gamma * p
    divsd %xmm5, %xmm8          # / rho
    sqrtsd %xmm8, %xmm8         # sqrt(...)

    # Add |u| to that
    movapd %xmm6, %xmm9
    andpd .L_abs_mask(%rip), %xmm9   # |u|
    addsd %xmm9, %xmm8          # |u| + sqrt(...)

    # Multiply by 1/dx
    mulsd %xmm3, %xmm8          # rate

    # Update maxrate if needed
    ucomisd %xmm4, %xmm8
    jbe .Lnext                  # if rate <= maxrate, skip

    movapd %xmm8, %xmm4         # maxrate = rate

.Lnext:
    decq %rcx
    jmp .Lloop

.Ldone:
    # Check maxrate != 0
    xorpd %xmm5, %xmm5
    ucomisd %xmm5, %xmm4
    jne .Lnonzero

    # maxrate == 0, return DBL_MAX
    movsd .L_dbl_max(%rip), %xmm0
    jmp .Lret

.Lnonzero:
    # return cfl / maxrate
    movapd %xmm1, %xmm0
    divsd %xmm4, %xmm0

.Lret:
    # Restore registers
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 8
.L_abs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
.L_one:
    .double 1.0
.L_dbl_max:
    .double 1.7976931348623157e+308   # DBL_MAX
