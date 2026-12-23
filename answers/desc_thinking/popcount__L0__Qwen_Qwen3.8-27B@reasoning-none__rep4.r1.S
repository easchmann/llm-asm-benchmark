    .text
    .globl popcount
    .type popcount, @function

popcount:
    # void popcount(long n, const unsigned long *a, long *counts)
    # rdi = n
    # rsi = a
    # rdx = counts

    testq %rdi, %rdi
    jle .Ldone

    # r10 = loop counter (i), start at 0
    xorq %r10, %r10

.Lloop:
    # Load a[i] into r11
    movq (%rsi, %r10, 8), %r11

    # Use POPCNT to count bits in r11
    popcntq %r11, %r11

    # Store result to counts[i]
    movq %r11, (%rdx, %r10, 8)

    # Increment i
    incq %r10

    # Loop if i < n
    cmpq %rdi, %r10
    jl .Lloop

.Ldone:
    ret
    .size popcount, .-popcount
