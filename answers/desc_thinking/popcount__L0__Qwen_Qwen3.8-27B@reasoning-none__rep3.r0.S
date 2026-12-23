    .text
    .globl popcount
    .p2align 4
popcount:
    # void popcount(long n, const unsigned long *a, long *counts)
    # %rdi = n
    # %rsi = a
    # %rdx = counts

    # System V: callee-saved registers we use: %rbx, %r12, %r13, %r14, %r15, %r8, %r9, %r10, %r11
    # We need: loop counter, pointer to a, pointer to counts
    # Let's use:
    # %rbx = n (remaining count) or loop index
    # %r12 = a pointer
    # %r13 = counts pointer
    # %r14 = temporary for value
    # %r15 = temp

    movq    %rdi, %rbx      # rbx = n
    movq    %rsi, %r12      # r12 = a
    movq    %rdx, %r13      # r13 = counts

    # We'll loop n times
    # For each element, compute popcount

    # We can use tzcnt + bsf approach or just use a loop with AND v-1.
    # Actually, let's use a simpler approach: for each element, we can use
    # the fact that popcount can be computed via a few bitwise operations
    # but that's complex. Let's just use the while loop approach since it's
    # straightforward and n is a runtime argument.
    #
    # Actually, for efficiency, let's use a different approach. We can use
    # the hardware popcnt instruction if available, but that's not guaranteed.
    # The problem says we can use SSE2, AVX, AVX2 but not AVX-512.
    # 
    # Let's think: we can compute popcount using the standard bit manipulation
    # tricks. But the simplest is to just loop.
    #
    # Actually, let me use a well-known popcount algorithm:
    # count = x - ((x >> 1) & 0x5555555555555555)
    # count = (count & 0x3333333333333333) + ((count >> 2) & 0x3333333333333333)
    # count = (count + (count >> 4)) & 0x0F0F0F0F0F0F0F0F
    # count = count + (count >> 8)
    # count = count + (count >> 16)
    # count = count + (count >> 32)
    # count = count & 0x3F
    #
    # This gives us popcount in ~6-7 instructions per element.

    # Let's use this approach.

    # Loop: for i = 0 to n-1
    testq   %rbx, %rbx
    jle     .Lend

.Lloop:
    # Load a[i]
    movq    (%r12), %r14
    addq    $8, %r12

    # Compute popcount of r14
    # Step 1: t = x - ((x >> 1) & 0x5555555555555555)
    movq    %r14, %r15
    shrq    $1, %r15
    andq    $0x5555555555555555, %r15
    subq    %r15, %r14        # r14 = t

    # Step 2: t = (t & 0x3333333333333333) + ((t >> 2) & 0x3333333333333333)
    movq    %r14, %r15
    shrq    $2, %r15
    andq    $0x3333333333333333, %r15
    andq    $0x3333333333333333, %r14
    addq    %r15, %r14        # r14 = t

    # Step 3: t = (t + (t >> 4)) & 0x0F0F0F0F0F0F0F0F
    movq    %r14, %r15
    shrq    $4, %r15
    addq    %r15, %r14
    andq    $0x0F0F0F0F0F0F0F0F, %r14  # r14 = t

    # Step 4: t = t + (t >> 8)
    movq    %r14, %r15
    shrq    $8, %r15
    addq    %r15, %r14

    # Step 5: t = t + (t >> 16)
    movq    %r14, %r15
    shrq    $16, %r15
    addq    %r15, %r14

    # Step 6: t = t + (t >> 32)
    movq    %r14, %r15
    shrq    $32, %r15
    addq    %r15, %r14

    # Step 7: t = t & 0x3F
    andq    $0x3F, %r14       # r14 = popcount

    # Store to counts[i]
    movq    %r14, (%r13)
    addq    $8, %r13

    # Decrement counter
    decq    %rbx
    jg      .Lloop

.Lend:
    ret

    .section .note.GNU-stack,"",@progbits
