    .text
    .globl sort8
    .type sort8, @function

sort8:
    # void sort8(long n, long *a)
    # System V: rdi = n, rsi = a
    # n is a positive multiple of 8
    # For each block of 8, sort the 8 elements in place.

    # We will process each block of 8 long (512 bits = 64 bytes).
    # For each block, we load 8 longs, sort them, and store back.

    # Use AVX2 for efficient 8-wide integer sorting.
    # Strategy: Use a sorting network / insertion sort via min/max operations.
    # 
    # A common approach for sorting 8 64-bit integers in an AVX2 register:
    # 1. Load 8 integers into a YMM register (256 bits, 4 x 64-bit lanes... wait, AVX2 YMM is 256 bits = 4 x 64-bit for integers? No: YMM is 256 bits = 2 x 128-bit lanes, each 128-bit lane has 2 x 64-bit integers. So YMM holds 4 x 64-bit integers. That's not 8.
    #
    # Correction: YMM register is 256 bits = 32 bytes. 32 bytes / 8 bytes per long = 4 longs. So YMM holds 4 longs.
    # To hold 8 longs, we need 512 bits, which is two YMM registers.
    #
    # Let's use two YMM registers: v0 and v1, each holding 4 longs.
    # v0: a[0..3], v1: a[4..7]
    #
    # Sorting network for 8 elements using 128-bit AVX2 operations on each half:
    # Actually, let's use a simpler approach: use cmp/blend or min/max to build a sorting network.
    #
    # For 8 elements, we can use a bitonic sort or a simple sorting network.
    # A well-known 8-element sorting network has depth 7 with 19 comparators.
    # But we can also do: sort the two 4-element halves, then merge.
    #
    # Let's sort 4 elements in each YMM register first, then merge the two sorted 4-element arrays.
    #
    # Sorting 4 64-bit integers in one YMM register (2 x 64-bit in each 128-bit lane, but we treat it as 4 independent 64-bit values):
    # Wait, AVX2 integer operations work on 64-bit elements within the 256-bit register.
    # So a YMM register has 4 64-bit integer elements: [e0, e1, e2, e3] where e0 is the lowest address.
    #
    # Sorting network for 4 elements (using min/max):
    #   minmax(0,1), minmax(2,3)
    #   minmax(0,2), minmax(1,3)  
    #   minmax(1,2)
    # This requires cross-lane operations which are expensive in AVX2.
    #
    # Alternative: Use a simpler approach. Since n is a multiple of 8 and we just need to sort each block of 8 independently,
    # we can use a naive approach: load 8 longs, use a simple sorting algorithm in registers, store back.
    #
    # Let's use a straightforward insertion sort or selection sort in scalar code, or use SSE2/AVX2 cleverly.
    #
    # Given the constraints, let me use a bitonic merge sort approach:
    # 1. Load 8 longs into 8 scalar registers or into AVX2 registers.
    # 2. Use a sorting network.
    #
    # Let's use 8 GP registers: rax, rcx, rdx, r8, r9, r10, r11, r12
    # Load the 8 elements, sort them with a sorting network, store back.
    #
    # Sorting network for 8 elements (Batcher's odd-even or bitonic):
    # Comparators (i,j) means: if a[i] > a[j], swap them.
    #
    # Bitonic sort for 8 elements:
    # Step 1: Sort pairs (0,1), (2,3), (4,5), (6,7)
    # Step 2: Sort 4-bit sequences: (0,2), (1,3), (4,6), (5,7)
    # Step 3: (0,4), (1,5), (2,6), (3,7)
    # Step 4: (1,5), (2,6)
    # Step 5: (0,4), (2,6) ... wait, let me use a known network.
    #
    # A known 8-element sorting network (19 comparators):
    # (0,1) (2,3) (4,5) (6,7)
    # (0,2) (1,3) (4,6) (5,7)
    # (0,4) (1,5) (2,6) (3,7)
    # (1,5) (2,6)
    # (0,4) (2,6)  -- hmm, this doesn't look right.
    #
    # Let me use insertion sort in scalar registers - it's simpler and correct:
    # For i = 1 to 7:
    #   key = a[i]
    #   j = i-1
    #   while j >= 0 and a[j] > key:
    #       a[j+1] = a[j]
    #       j--
    #   a[j+1] = key
    #
    # This is O(n^2) but for n=8 per block, it's at most 28 comparisons, which is fine.

    # Let's use a hybrid: use AVX2 to load/store, and scalar for the sort logic within each block.
    # Actually, let me just use scalar loads and stores for clarity and correctness.

    movq    %rdi, %rax        # rax = n
    movq    %rsi, %rbx        # rbx = a

    .Lloop:
        # Process one block of 8 elements at rbx
        # Load 8 longs into rax, rcx, rdx, r8, r9, r10, r11, r12
        movq    0(%rbx), %r8
        movq    8(%rbx), %r9
        movq    16(%rbx), %r10
        movq    24(%rbx), %r11
        movq    32(%rbx), %r12
        movq    40(%rbx), %r13
        movq    48(%rbx), %r14
        movq    56(%rbx), %r15

        # Sort r8, r9, r10, r11, r12, r13, r14, r15 in ascending order
        # Using insertion sort:
        # i=1 (r9): compare with r8
        cmpq    %r8, %r9
        jle     .L1_skip1
        movq    %r9, %r8
    .L1_skip1:
        # i=2 (r10): compare with r9, then r8
        cmpq    %r9, %r10
        jle     .L2_skip1
        movq    %r10, %r9
        cmpq    %r8, %r10
        jle     .L2_skip2
        movq    %r10, %r8
    .L2_skip2:
        # i=3 (r11): compare with r10, r9, r8
        cmpq    %r10, %r11
        jle     .L3_skip1
        movq    %r11, %r10
        cmpq    %r9, %r11
        jle     .L3_skip2
        movq    %r11, %r9
        cmpq    %r8, %r11
        jle     .L3_skip3
        movq    %r11, %r8
    .L3_skip3:
        # i=4 (r12): compare with r11, r10, r9, r8
        cmpq    %r11, %r12
        jle     .L4_skip1
        movq    %r12, %r11
        cmpq    %r10, %r12
        jle     .L4_skip2
        movq    %r12, %r10
        cmpq    %r9, %r12
        jle     .L4_skip3
        movq    %r12, %r9
        cmpq    %r8, %r12
        jle     .L4_skip4
        movq    %r12, %r8
    .L4_skip4:
        # i=5 (r13): compare with r12, r11, r10, r9, r8
        cmpq    %r12, %r13
        jle     .L5_skip1
        movq    %r13, %r12
        cmpq    %r11, %r13
        jle     .L5_skip2
        movq    %r13, %r11
        cmpq    %r10, %r13
        jle     .L5_skip3
        movq    %r13, %r10
        cmpq    %r9, %r13
        jle     .L5_skip4
        movq    %r13, %r9
        cmpq    %r8, %r13
        jle     .L5_skip5
        movq    %r13, %r8
    .L5_skip5:
        # i=6 (r14): compare with r13, r12, r11, r10, r9, r8
        cmpq    %r13, %r14
        jle     .L6_skip1
        movq    %r14, %r13
        cmpq    %r12, %r14
        jle     .L6_skip2
        movq    %r14, %r12
        cmpq    %r11, %r14
        jle     .L6_skip3
        movq    %r14, %r11
        cmpq    %r10, %r14
        jle     .L6_skip4
        movq    %r14, %r10
        cmpq    %r9, %r14
        jle     .L6_skip5
        movq    %r14, %r9
        cmpq    %r8, %r14
        jle     .L6_skip6
        movq    %r14, %r8
    .L6_skip6:
        # i=7 (r15): compare with r14, r13, r12, r11, r10, r9, r8
        cmpq    %r14, %r15
        jle     .L7_skip1
        movq    %r15, %r14
        cmpq    %r13, %r15
        jle     .L7_skip2
        movq    %r15, %r13
        cmpq    %r12, %r15
        jle     .L7_skip3
        movq    %r15, %r12
        cmpq    %r11, %r15
        jle     .L7_skip4
        movq    %r15, %r11
        cmpq    %r10, %r15
        jle     .L7_skip5
        movq    %r15, %r10
        cmpq    %r9, %r15
        jle     .L7_skip6
        movq    %r15, %r9
        cmpq    %r8, %r15
        jle     .L7_skip7
        movq    %r15, %r8
    .L7_skip7:

        # Store back
        movq    %r8,  0(%rbx)
        movq    %r9,  8(%rbx)
        movq    %r10, 16(%rbx)
        movq    %r11, 24(%rbx)
        movq    %r12, 32(%rbx)
        movq    %r13, 40(%rbx)
        movq    %r14, 48(%rbx)
        movq    %r15, 56(%rbx)

        # Advance to next block
        addq    $64, %rbx
        subq    $8, %rax
        jne     .Lloop

    ret
    .size sort8, .-sort8
