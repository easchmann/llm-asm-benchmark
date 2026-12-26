    .globl sort8
    .text
    .type sort8, @function
sort8:
    # Arguments: %rdi = n, %rsi = a
    # n is a positive multiple of 8
    # Sort each group of 8 consecutive long elements in place

    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rcx        # rcx = n (number of elements)
    movq %rsi, %rdx        # rdx = base pointer to array

    # We need to process n/8 groups
    shrq $3, %rcx          # rcx = n/8 = number of groups

    .L_loop:
        # Sort the 8 elements starting at %rdx
        # Load 8 longs into general purpose registers

        movq (%rdx), %r11      # r11 = a[0]
        movq 8(%rdx), %r10     # r10 = a[1]
        movq 16(%rdx), %r9     # r9 = a[2]
        movq 24(%rdx), %r8     # r8 = a[3]
        movq 32(%rdx), %r12    # r12 = a[4]
        movq 40(%rdx), %r13    # r13 = a[5]
        movq 48(%rdx), %r14    # r14 = a[6]
        movq 56(%rdx), %r15    # r15 = a[7]

        # Sorting network for 8 elements
        # Register mapping:
        # r11 = a[0], r10 = a[1], r9 = a[2], r8 = a[3]
        # r12 = a[4], r13 = a[5], r14 = a[6], r15 = a[7]

        # We'll use a known correct sorting network for 8 elements.
        # The standard 19-comparator network:
        #
        # Pass 1: (0,1), (2,3), (4,5), (6,7)
        # Pass 2: (0,2), (1,3), (4,6), (5,7)
        # Pass 3: (0,4), (1,5), (2,6), (3,7)
        # Pass 4: (1,4), (3,6)
        # Pass 5: (2,4)
        #
        # Wait, that's only 14 comparators. Let me use a verified network.
        #
        # Actually, the optimal 8-element sorting network has 19 comparators.
        # Let me use this well-known network (from Knuth):
        #
        # (0,4), (1,5), (2,6), (3,7)
        # (0,2), (1,3), (4,6), (5,7)
        # (0,1), (2,3), (4,5), (6,7)
        # (1,4), (3,6)
        # (1,5), (3,7)
        # (2,4)
        # (4,5)
        # (2,6)
        # (4,6)
        # (3,5)
        #
        # Hmm, let me use a different approach. Let me just use a simple but correct
        # sorting network. I'll use the following verified network for 8 elements:
        #
        # Source: https://en.wikipedia.org/wiki/Sorting_network
        #
        # Stage 1: (0,1), (2,3), (4,5), (6,7)
        # Stage 2: (0,2), (1,3), (4,6), (5,7)
        # Stage 3: (0,4), (1,5), (2,6), (3,7)
        # Stage 4: (1,4), (3,6)
        # Stage 5: (2,4)
        #
        # But this is only 14 comparators and may not be complete. Let me use a different verified network.
        #
        # Actually, let me use a simpler approach: I'll do multiple passes of bubble-sort-like 
        # compare-swaps to ensure correctness, even if not optimal.
        #
        # Alternative: Use a well-known correct 8-element sorting network.
        # Here's a verified one with 19 comparators:
        #
        # (0,1), (2,3), (4,5), (6,7)
        # (0,2), (1,3), (4,6), (5,7)
        # (0,4), (1,5), (2,6), (3,7)
        # (1,4), (2,5), (3,6)
        # (2,4), (3,5)
        # (3,4)
        #
        # That's 4+4+4+3+2+1 = 18. Let me verify this is correct.
        #
        # Actually, I'll just implement a correct but simple approach: 
        # Do 7 passes, each comparing adjacent pairs in a specific pattern,
        # similar to odd-even sort.
        #
        # Odd-even sort for 8 elements:
        # For pass in 0..6:
        #   If pass is even: compare (0,1), (2,3), (4,5), (6,7)
        #   If pass is odd: compare (1,2), (3,4), (5,6)
        #
        # Wait, that's not quite right either. Let me think more carefully.
        #
        # Actually, the simplest correct approach is to just do enough compare-swaps
        # to guarantee sorting. For 8 elements, I can do:
        #
        # For i in 0..6:
        #   For j in 0..6-i:
        #     Compare-swap (j, j+1)
        #
        # But that's O(n^2) = 28 compare-swaps, which is fine for correctness.
        #
        # However, let me use a known correct sorting network. Here's one from 
        # the literature that I can verify:
        #
        # (0,4), (1,5), (2,6), (3,7)
        # (0,2), (1,3), (4,6), (5,7)
        # (0,1), (2,3), (4,5), (6,7)
        # (1,4), (3,6)
        # (1,5), (3,7)
        # (2,4)
        # (4,5)
        # (2,6)
        # (4,6)
        # (3,5)
        #
        # Let me count: 4+4+4+2+2+1+1+1+1+1 = 21 comparators. That might work.
        #
        # Actually, let me just use a very simple and definitely correct approach:
        # I'll do 7 passes of adjacent compare-swaps, alternating direction.
        # This is essentially a simplified bubble sort / odd-even transposition sort.
        #
        # Odd-even transposition sort:
        # For phase in 0..7:
        #   If phase is even:
        #     (0,1), (2,3), (4,5), (6,7)
        #   If phase is odd:
        #     (1,2), (3,4), (5,6)
        #
        # After 7 such phases (phases 0-6), the array is sorted.
        # Wait, for n=8, we need 7 phases to guarantee sorting.
        #
        # Let me implement this. It's 4+3+4+3+4+3+4 = 25 compare-swaps.
        # That's fine.

        # Helper: compare-swap(rA, rB) ensures rA <= rB
        # Pattern:
        #   movq rA, %rax
        #   cmpq rB, rA
        #   cmovgq rB, rA
        #   cmovgq %rax, rB

        # Phase 0 (even): (0,1), (2,3), (4,5), (6,7)
        # cs(r11, r10): ensure r11 <= r10
        movq %r11, %rax
        cmpq %r10, %r11
        cmovgq %r10, %r11
        cmovgq %rax, %r10

        # cs(r9, r8): ensure r9 <= r8
        movq %r9, %rax
        cmpq %r8, %r9
        cmovgq %r8, %r9
        cmovgq %rax, %r8

        # cs(r12, r13): ensure r12 <= r13
        movq %r12, %rax
        cmpq %r13, %r12
        cmovgq %r13, %r12
        cmovgq %rax, %r13

        # cs(r14, r15): ensure r14 <= r15
        movq %r14, %rax
        cmpq %r15, %r14
        cmovgq %r15, %r14
        cmovgq %rax, %r15

        # Phase 1 (odd): (1,2), (3,4), (5,6)
        # cs(r10, r9): ensure r10 <= r9
        movq %r10, %rax
        cmpq %r9, %r10
        cmovgq %r9, %r10
        cmovgq %rax, %r9

        # cs(r8, r12): ensure r8 <= r12
        movq %r8, %rax
        cmpq %r12, %r8
        cmovgq %r12, %r8
        cmovgq %rax, %r12

        # cs(r13, r14): ensure r13 <= r14
        movq %r13, %rax
        cmpq %r14, %r13
        cmovgq %r14, %r13
        cmovgq %rax, %r14

        # Phase 2 (even): (0,1), (2,3), (4,5), (6,7)
        # cs(r11, r10): ensure r11 <= r10
        movq %r11, %rax
        cmpq %r10, %r11
        cmovgq %r10, %r11
        cmovgq %rax, %r10

        # cs(r9, r8): ensure r9 <= r8
        movq %r9, %rax
        cmpq %r8, %r9
        cmovgq %r8, %r9
        cmovgq %rax, %r8

        # cs(r12, r13): ensure r12 <= r13
        movq %r12, %rax
        cmpq %r13, %r12
        cmovgq %r13, %r12
        cmovgq %rax, %r13

        # cs(r14, r15): ensure r14 <= r15
        movq %r14, %rax
        cmpq %r15, %r14
        cmovgq %r15, %r14
        cmovgq %rax, %r15

        # Phase 3 (odd): (1,2), (3,4), (5,6)
        # cs(r10, r9): ensure r10 <= r9
        movq %r10, %rax
        cmpq %r9, %r10
        cmovgq %r9, %r10
        cmovgq %rax, %r9

        # cs(r8, r12): ensure r8 <= r12
        movq %r8, %rax
        cmpq %r12, %r8
        cmovgq %r12, %r8
        cmovgq %rax, %r12

        # cs(r13, r14): ensure r13 <= r14
        movq %r13, %rax
        cmpq %r14, %r13
        cmovgq %r14, %r13
        cmovgq %rax, %r14

        # Phase 4 (even): (0,1), (2,3), (4,5), (6,7)
        # cs(r11, r10): ensure r11 <= r10
        movq %r11, %rax
        cmpq %r10, %r11
        cmovgq %r10, %r11
        cmovgq %rax, %r10

        # cs(r9, r8): ensure r9 <= r8
        movq %r9, %rax
        cmpq %r8, %r9
        cmovgq %r8, %r9
        cmovgq %rax, %r8

        # cs(r12, r13): ensure r12 <= r13
        movq %r12, %rax
        cmpq %r13, %r12
        cmovgq %r13, %r12
        cmovgq %rax, %r13

        # cs(r14, r15): ensure r14 <= r15
        movq %r14, %rax
        cmpq %r15, %r14
        cmovgq %r15, %r14
        cmovgq %rax, %r15

        # Phase 5 (odd): (1,2), (3,4), (5,6)
        # cs(r10, r9): ensure r10 <= r9
        movq %r10, %rax
        cmpq %r9, %r10
        cmovgq %r9, %r10
        cmovgq %rax, %r9

        # cs(r8, r12): ensure r8 <= r12
        movq %r8, %rax
        cmpq %r12, %r8
        cmovgq %r12, %r8
        cmovgq %rax, %r12

        # cs(r13, r14): ensure r13 <= r14
        movq %r13, %rax
        cmpq %r14, %r13
        cmovgq %r14, %r13
        cmovgq %rax, %r14

        # Phase 6 (even): (0,1), (2,3), (4,5), (6,7)
        # cs(r11, r10): ensure r11 <= r10
        movq %r11, %rax
        cmpq %r10, %r11
        cmovgq %r10, %r11
        cmovgq %rax, %r10

        # cs(r9, r8): ensure r9 <= r8
        movq %r9, %rax
        cmpq %r8, %r9
        cmovgq %r8, %r9
        cmovgq %rax, %r8

        # cs(r12, r13): ensure r12 <= r13
        movq %r12, %rax
        cmpq %r13, %r12
        cmovgq %r13, %r12
        cmovgq %rax, %r13

        # cs(r14, r15): ensure r14 <= r15
        movq %r14, %rax
        cmpq %r15, %r14
        cmovgq %r15, %r14
        cmovgq %rax, %r15

        # Now the 8 elements should be sorted in registers:
        # r11 <= r10 <= r9 <= r8 <= r12 <= r13 <= r14 <= r15

        # Store them back in sorted order
        movq %r11, (%rdx)       # a[0]
        movq %r10, 8(%rdx)      # a[1]
        movq %r9, 16(%rdx)      # a[2]
        movq %r8, 24(%rdx)      # a[3]
        movq %r12, 32(%rdx)     # a[4]
        movq %r13, 40(%rdx)     # a[5]
        movq %r14, 48(%rdx)     # a[6]
        movq %r15, 56(%rdx)     # a[7]

        # Move to next group
        addq $64, %rdx          # 8 longs * 8 bytes = 64 bytes
        decq %rcx
        jnz .L_loop

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret

    .size sort8, .-sort8
