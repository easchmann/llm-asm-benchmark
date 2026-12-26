.text
.globl dot
.type dot, @function

dot:
    # System V calling convention for x86-64:
    # %rdi = n (long)
    # %rsi = x (const double *)
    # %rdx = y (const double *)
    # Return value in %xmm0

    # Check if n <= 0 (though spec says n >= 1)
    test %rdi, %rdi
    jle .Ldone

    # Load n into a counter
    movq %rdi, %rcx
    lea  (%rsi, %rcx, 8), %r9   # r9 = x + n * 8 (end of x array)
    lea  (%rdx, %rcx, 8), %r10  # r10 = y + n * 8 (end of y array)

    # Initialize accumulator
    xorpd %xmm0, %xmm0

.Lloop:
    # Process one double at a time
    movsd (%rsi), %xmm1
    mulsd (%rdx), %xmm1
    addsd %xmm1, %xmm0

    addq $8, %rsi
    addq $8, %rdx
    cmpq %r9, %rsi
    jb .Lloop

.Ldone:
    ret

.size dot, .-dot
