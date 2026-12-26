    .text
    .globl popcount
    .type popcount, @function
popcount:
    # void popcount(long n, const unsigned long *a, long *counts)
    # rdi = n, rsi = a, rdx = counts
    # We'll process elements one by one using the popcnt instruction.
    # n >= 1, so we don't need to handle n = 0, but we'll add a check just in case.

    # Check if n <= 0
    testq   %rdi, %rdi
    jle     .Ldone

    # Save the loop counter in rcx
    movq    %rdi, %rcx

    # Set up pointers: r8 = a, r9 = counts
    movq    %rsi, %r8
    movq    %rdx, %r9

.Lloop:
    # Load a[i] into rax
    movq    (%r8), %rax

    # Compute popcount
    popcntq %rax, %rax

    # Store to counts[i]
    movq    %rax, (%r9)

    # Advance pointers by 8 bytes (one 64-bit element)
    addq    $8, %r8
    addq    $8, %r9

    # Decrement counter
    decq    %rcx
    jne     .Lloop

.Ldone:
    ret
    .size popcount, .-popcount
