    .globl nrm2
    .text
    .type nrm2, @function
nrm2:
    # System V: %rdi = n, %rsi = x, return in %xmm0
    # n >= 1 guaranteed

    # Handle n == 0 just in case
    test %rdi, %rdi
    jle .Lreturn_zero

    # Initialize accumulator to 0
    xorpd %xmm0, %xmm0    # [0, 0]

    movq %rsi, %rax       # %rax = pointer
    movq %rdi, %rcx       # %rcx = n

    # Process elements in a loop
.Lloop:
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rax
    decq %rcx
    jnz .Lloop

.Lsqrt:
    sqrtsd %xmm0, %xmm0
    ret

.Lreturn_zero:
    xorpd %xmm0, %xmm0
    ret

    .size nrm2, .-nrm2
