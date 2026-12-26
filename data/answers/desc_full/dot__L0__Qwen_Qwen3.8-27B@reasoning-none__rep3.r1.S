# x86-64 Linux, System V ABI
# double dot(long n, const double *x, const double *y)

    .text
    .globl dot
    .type dot, @function

dot:
    # Args: %rdi = n, %rsi = x, %rdx = y
    # Return: %xmm0

    testq %rdi, %rdi
    jle .Lret_zero

    # Initialize accumulator to 0.0
    pxor %xmm0, %xmm0

    # If n is odd, handle the first element to make n even
    testq $1, %rdi
    je .Lhandle_even

    # Odd n: handle one element
    movsd (%rsi), %xmm1
    movsd (%rdx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    # Advance
    addq $8, %rsi
    addq $8, %rdx
    subq $1, %rdi

.Lhandle_even:
    # Now n is even (and >= 0)
    # Process 2 at a time
    cmpq $2, %rdi
    jb .Lret_accum

.Lloop2:
    # Load x[i], x[i+1]
    movapd (%rsi), %xmm1
    # Load y[i], y[i+1]
    movapd (%rdx), %xmm2
    # Element-wise multiply
    mulpd %xmm2, %xmm1
    # Add to accumulator
    addpd %xmm1, %xmm0

    addq $16, %rsi
    addq $16, %rdx
    subq $2, %rdi

    cmpq $2, %rdi
    jae .Lloop2

.Lret_accum:
    # Need to sum the two doubles in xmm0 to get a scalar result
    # Move upper double to another register and add
    movhlps %xmm0, %xmm1
    addsd %xmm1, %xmm0

.Lret_zero:
    ret

    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
