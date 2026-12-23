    .text
    .globl scal
    .type scal, @function

scal:
    # System V ABI for: void scal(long n, double a, double *x)
    #   %rdi = n
    #   %xmm0 = a
    #   %rsi = x
    #
    # x has n elements. We need to compute x[i] = a * x[i] for i = 0..n-1.
    #
    # We'll use SSE2 with 2 doubles at a time (16 bytes).
    # Use unaligned moves since we don't know alignment.

    # If n <= 0, return (though problem says n >= 1)
    testq %rdi, %rdi
    jle   .Ldone

    # %rdi = n (count of elements remaining)
    # %rsi = pointer to current element
    # %xmm0 = a

    # Main loop: process 4 doubles at a time for efficiency,
    # then fall through to handle 2 or 1.
    # Actually, let's keep it simple: process 2 at a time.

    # We'll use a loop that handles at least 2 elements at a time,
    # then handles the tail (1 element) separately.

.Lloop:
    # Check if we have at least 2 elements left
    cmpq $2, %rdi
    jl  .Ltail

    # Load 2 doubles from x
    movupd (%rsi), %xmm1
    mulpd  %xmm0, %xmm1
    movupd %xmm1, (%rsi)

    # Advance pointer by 16 bytes (2 doubles), decrement count by 2
    addq $16, %rsi
    subq $2, %rdi

    jmp .Lloop

.Ltail:
    # 0 or 1 elements remaining
    testq %rdi, %rdi
    jle .Ldone

    # One element left
    movupd (%rsi), %xmm1
    mulpd  %xmm0, %xmm1
    movupd %xmm1, (%rsi)

.Ldone:
    ret
    .size scal, .-scal
