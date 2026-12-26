    .globl popcount
    .type popcount, @function

popcount:
    # System V calling convention:
    # rdi = n
    # rsi = a
    # rdx = counts
    #
    # We need to iterate over n elements.
    # For each element, compute popcount of the 64-bit value.
    #
    # We'll use the standard bit-spread popcount algorithm for 64-bit integers.
    # Then store the result into counts[i].
    #
    # Strategy: simple loop, processing one element at a time (or a few at a time
    # for some unrolling). Let's do a simple loop first for correctness, then
    # consider unrolling.
    #
    # Actually, let's just do a straightforward loop. We can unroll by 4 for
    # some performance, but let's keep it simple and correct first.

    # Save callee-saved registers if needed. We'll use rax, rcx, r8, r9, r10, r11
    # as scratch. We need to preserve rbx, rbp, r12, r13, r14, r15 if we use them.
    # Let's use a few registers carefully.

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # rdi = n, rsi = a, rdx = counts
    # We'll use:
    #   rdi = counter (i), initially 0, increments
    #   rsi = a (pointer to input)
    #   rdx = counts (pointer to output)
    #   rax = temporary for popcount computation
    #   rcx = temporary
    #   r8  = temporary
    #   r9  = temporary
    #   r12 = n (original)
    #   r13 = a (original)
    #   r14 = counts (original)

    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = a
    movq    %rdx, %r14      # r14 = counts

    # Loop: process one element per iteration
    #   i from 0 to n-1
    #   load a[i], compute popcount, store to counts[i]

    movq    $0, %rdi        # i = 0

.Lloop:
    # Load a[i]
    movq    (%r13, %rdi, 8), %rax

    # Popcount of rax (64-bit)
    # Standard algorithm:
    #   rax = rax - (rax >> 1) & 0x5555...
    #   rax = (rax & 0x3333...) + ((rax >> 2) & 0x3333...)
    #   rax = (rax + (rax >> 4)) & 0x0F0F...
    #   rax = (rax + (rax >> 8)) * 0x0101010101010101 >> 56
    # Or use the well-known sequence:
    #   rax = rax - (rax >> 1) & 0x5555555555555555
    #   rax = (rax & 0x3333333333333333) + ((rax >> 2) & 0x3333333333333333)
    #   rax = (rax + (rax >> 4)) & 0x0F0F0F0F0F0F0F0F
    #   rax = (rax * 0x0101010101010101) >> 56

    movq    %rax, %rcx
    shrq    $1, %rcx
    andq    $0x5555555555555555, %rcx
    subq    %rcx, %rax
    # rax now has 2-bit counts in pairs of bits

    movq    %rax, %rcx
    andq    $0x3333333333333333, %rcx
    shrq    $2, %rax
    andq    $0x3333333333333333, %rax
    addq    %rcx, %rax
    # rax now has 4-bit counts in groups of 4 bits

    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    andq    $0x0F0F0F0F0F0F0F0F, %rax
    # rax now has 8-bit counts in each byte

    # Sum all bytes: multiply by 0x0101010101010101 and shift right by 56
    imulq   $0x0101010101010101, %rax
    shrq    $56, %rax
    # rax now has the popcount

    # Store to counts[i]
    movq    %rax, (%r14, %rdi, 8)

    # Increment i
    incq    %rdi

    # Check if i < n
    cmpq    %rdi, %r12
    jne     .Lloop

    # epilogue
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size popcount, .-popcount
