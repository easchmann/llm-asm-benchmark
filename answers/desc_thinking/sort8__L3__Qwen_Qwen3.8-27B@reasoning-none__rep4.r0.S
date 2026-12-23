# void sort8(long n, long *a)
# Sort each consecutive group of 8 elements into ascending order.
# 
# Approach: For each group of 8, perform bitonic sort using scalar x86-64
# comparisons. Since we cannot easily do parallel 8-element sorts with
# simple SIMD instructions for 64-bit integers efficiently without complex
# logic, we use scalar comparisons for each group.
#
# For each group of 8 elements (indices i to i+7), we perform:
# 1. Sort pairs: (a0,a1), (a2,a3), (a4,a5), (a6,a7)
# 2. Sort quadruples: (a0..a3), (a4..a7) 
# 3. Merge to sort all 8
#
# Actually, let's use a simpler approach: for each group of 8, do a full
# insertion sort or use a known bitonic sort pattern.
#
# Let me use a simpler approach: for each group of 8 elements, perform
# an insertion sort using scalar operations.
#
# n is in %rdi, a is in %rsi

    .text
    .globl sort8

sort8:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %rcx
    pushq   %rdx
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11

    # %rdi = n, %rsi = a
    # Number of groups = n / 8
    movq    %rsi, %r8       # r8 = a (pointer)
    movq    %rdi, %rcx
    sarq    $3, %rcx        # rcx = n / 8 (number of groups)

    # If no groups, return
    testq   %rcx, %rcx
    je      .Ldone

.Lgroup_loop:
    # For each group, sort 8 consecutive longs
    # a[i] is at r8, a[i+1] at r8+8, ..., a[i+7] at r8+56
    #
    # We'll use insertion sort on these 8 elements.
    # Load all 8 into registers for efficiency.
    movq    0(%r8),  %rdx     # a[i]
    movq    8(%r8),  %r9      # a[i+1]
    movq    16(%r8), %r10     # a[i+2]
    movq    24(%r8), %r11     # a[i+3]
    # Need more registers - use stack or other approach
    # Let me use a different approach: do pairwise sort then merge

    # Actually, let me do a proper sort using a simple algorithm.
    # For 8 elements, we can use bitonic sort with 3 stages.
    # 
    # Bitonic sort for 8 elements (ascending):
    # Stage 1: sort pairs (distance 1)
    #   compare-swap (0,1), (2,3), (4,5), (6,7)
    # Stage 2: sort quadruples (distance 2)
    #   compare-swap (0,2), (1,3), (4,6), (5,7)
    #   compare-swap (0,1), (2,3), (4,5), (6,7)  -- wait, this isn't quite right
    #
    # Let me use the standard bitonic sort pattern for n=8:
    # 
    # Pass 1 (k=1): sort pairs
    #   (0,1), (2,3), (4,5), (6,7)
    # Pass 2 (k=2): sort quadruples, first half ascending, second half descending? 
    # 
    # Actually, let me just use a simple and correct approach:
    # Perform insertion sort on 8 elements in memory.

    # Insertion sort for 8 elements
    # a[i] is the "sorted" portion initially just the first element
    # For j = i+1 to i+7, insert a[j] into sorted portion a[i..j-1]

    movq    %r8, %r9          # r9 = base pointer of this group

    # Element 0 is already in place
    # For j = 1 to 7:
    #   key = a[base + j*8]
    #   i = j-1
    #   while i >= 0 and a[base + i*8] > key:
    #       a[base + (i+1)*8] = a[base + i*8]
    #       i--
    #   a[base + (i+1)*8] = key

    # We'll unroll this somewhat. Let's just do a clean loop per group.

    # Let me use a cleaner approach with explicit comparisons.
    # For 8 elements, we can do:
    
    # Load all 8 elements
    movq    0(%r8),  %rdx      # e0
    movq    8(%r8),  %r9       # e1
    movq    16(%r8), %r10      # e2
    movq    24(%r8), %r11      # e3
    # Need 4 more - use stack slots
    movq    32(%r8), -8(%rbp)  # e4
    movq    40(%r8), -16(%rbp) # e5
    movq    48(%r8), -24(%rbp) # e6
    movq    56(%r8), -32(%rbp) # e7

    # Now sort these 8 values using bitonic sort pattern
    # 
    # Bitonic sort for 8 elements in registers:
    # 
    # Step 1: Sort pairs (indices: 0-1, 2-3, 4-5, 6-7)
    cmpq    %r9, %rdx
    cmovge  %rdx, %r9          # if e0 >= e1, swap: r9=e0, rdx=e1  -- wait, let me think
    # Actually, let me just do explicit min/max:
    # min = min(a,b), max = max(a,b)
    # If a > b: swap
    
    # Pair (e0, e1) in (%rdx, %r9)
    cmpq    %r9, %rdx
    jle     1f
    movq    %rdx, %rax
    movq    %r9, %rdx
    movq    %rax, %r9
1:
    # Pair (e2, e3) in (%r10, %r11)
    cmpq    %r11, %r10
    jle     2f
    movq    %r10, %rax
    movq    %r11, %r10
    movq    %rax, %r11
2:
    # Pair (e4, e5) in (-8(%rbp), -16(%rbp))
    movq    -8(%rbp), %rax
    movq    -16(%rbp), %rcx
    cmpq    %rcx, %rax
    jle     3f
    movq    %rcx, -8(%rbp)
    movq    %rax, -16(%rbp)
3:
    # Pair (e6, e7) in (-24(%rbp), -32(%rbp))
    movq    -24(%rbp), %rax
    movq    -32(%rbp), %rcx
    cmpq    %rcx, %rax
    jle     4f
    movq    %rcx, -24(%rbp)
    movq    %rax, -32(%rbp)
4:

    # Step 2: Sort quadruples
    # First quadruple (e0-e3): we need to merge the two sorted pairs
    # Compare e0 vs e2, e1 vs e3, then cross-compare
    # 
    # After step 1: e0<=e1 and e2<=e3
    # Compare e0 and e2:
    #   if e0 > e2: swap e0,e2 and e1,e3? No...
    # 
    # For bitonic sort, we need to interleave. Let me use a different method.
    # Let me just do a full merge of the two sorted pairs.
    #
    # We have sorted pairs: [e0,e1] and [e2,e3]
    # Merge them into sorted [f0,f1,f2,f3]
    
    # Compare e0 and e2
    cmpq    %r10, %rdx         # e2 vs e0
    jle     5f                 # if e2 <= e0, f0=e0
    # f0 = e2, and we need to merge e0,e1 with e3
    movq    %r10, %rax         # f0 = e2
    # Now merge [e0, e1] with [e3]: f1 = min(e0, e3)
    cmpq    %r11, %rdx         # e3 vs e0
    jle     6f                 # if e3 <= e0, f1=e3
    movq    %rdx, %rcx         # f1 = e0
    movq    %r9, %rdx          # remaining: e1
    movq    %r11, %r10         # e3 is still e3
    # f2 = min(e1, e3)
    cmpq    %r10, %rdx
    jle     7f
    xchgq   %rdx, %r10         # wait, this is getting messy
    
    # Let me use a cleaner approach. Let me just use a simple O(n^2) sort
    # with explicit comparisons for all pairs in a known pattern.
    # 
    # For 8 elements, I'll use the following comparison network (from
    # a known 8-element sorting network):
    # 
    # Comparisons (min, max) where we ensure element at first index <= element at second:
    # Round 1:
    #   (0,1), (2,3), (4,5), (6,7)
    # Round 2:
    #   (0,2), (1,3), (4,6), (5,7)
    #   (0,1), (2,3), (4,5), (6,7)
    # Round 3:
    #   (0,4), (1,5), (2,6), (3,7)
    #   (0,2), (1,3), (4,6), (5,7)
    #   (0,1), (2,3), (4,5), (6,7)
    #
    # Wait, this might not be a complete sorting network. Let me use the
    # standard bitonic sort network for 8 elements:
    #
    # Bitonic sort for 8 (all ascending):
    # 
    # k=1: sort pairs
    #   (0,1),(2,3),(4,5),(6,7)
    # k=2: sort 4-element groups
    #   (0,2),(1,3),(4,6),(5,7)
    #   (0,1),(2,3),(4,5),(6,7)  -- this makes each 4-element group sorted
    # k=4: sort 8-element group
    #   (0,4),(1,5),(2,6),(3,7)
    #   (0,2),(1,3),(4,6),(5,7)
    #   (0,1),(2,3),(4,5),(6,7)
    #
    # This should work. Let me redo with this pattern.
    #
    # Reset: reload all elements
    movq    0(%r8),  %rdx      # e0
    movq    8(%r8),  %r9       # e1
    movq    16(%r8), %r10      # e2
    movq    24(%r8), %r11      # e3
    movq    32(%r8), -8(%rbp)  # e4
    movq    40(%r8), -16(%rbp) # e5
    movq    48(%r8), -24(%rbp) # e6
    movq    56(%r8), -32(%rbp) # e7

    # Helper macro-like approach using cmov for compare-swap
    # compare-swap(a, b): if a > b, swap them
    
    # Round 1: (0,1), (2,3), (4,5), (6,7)
    # (e0, e1) = (%rdx, %r9)
    cmpq    %r9, %rdx
    cmovge  %rdx, %r9
    cmovgl  %r9, %rdx
    # (e2, e3) = (%r10, %r11)
    cmpq    %r11, %r10
    cmovge  %r10, %r11
    cmovgl  %r11, %r10
    # (e4, e5) = (-8(%rbp), -16(%rbp))
    movq    -8(%rbp), %rax
    movq    -16(%rbp), %rcx
    cmpq    %rcx, %rax
    cmovge  %rax, %rcx
    cmovgl  %rcx, %rax
    movq    %rax, -8(%rbp)
    movq    %rcx, -16(%rbp)
    # (e6, e7) = (-24(%rbp), -32(%rbp))
    movq    -24(%rbp), %rax
    movq    -32(%rbp), %rcx
    cmpq    %rcx, %rax
    cmovge  %rax, %rcx
    cmovgl  %rcx, %rax
    movq    %rax, -24(%rbp)
    movq    %rcx, -32(%rbp)

    # Round 2: (0,2), (1,3), (4,6), (5,7)
    # (e0, e2) = (%rdx, %r10)
    cmpq    %r10, %rdx
    cmovge  %rdx, %r10
    cmovgl  %r10, %rdx
    # (e1, e3) = (%r9, %r11)
    cmpq    %r11, %r9
    cmovge  %r9, %r11
    cmovgl  %r11, %r9
    # (e4, e6) = (-8(%rbp), -24(%rbp))
    movq    -8(%rbp), %rax
    movq    -24(%rbp), %rcx
    cmpq    %rcx, %rax
    cmovge  %rax, %rcx
    cmovgl  %rcx, %rax
    movq    %rax, -8(%rbp)
    movq    %rcx, -24(%rbp)
    # (e5, e7) = (-16(%rbp), -32(%rbp))
    movq    -16(%rbp), %rax
    movq    -32(%rbp), %rcx
    cmpq    %rcx, %rax
    cmovge  %rax, %rcx
    cmovgl  %rcx, %rax
    movq    %rax, -16(%rbp)
    movq    %rcx, -32(%rbp)

    # Round 2 continued: (0,1), (2,3), (4,5), (6,7)
    # (e0, e1) = (%rdx, %r9)
    cmpq    %r9, %rdx
    cmovge  %rdx, %r9
    cmovgl  %r9, %rdx
    # (e2, e3) = (%r10, %r11)
    cmpq    %r11, %r10
    cmovge  %r10, %r11
    cmovgl  %r11, %r10
    # (e4, e5) = (-8(%rbp), -16(%rbp))
    movq    -8(%rbp), %rax
    movq    -16(%rbp), %rcx
    cmpq    %rcx, %rax
    cmovge  %rax, %rcx
    cmovgl  %rcx, %rax
    movq    %rax, -8(%rbp)
    movq    %rcx, -16(%rbp)
    # (e6, e7) = (-24(%rbp), -32(%rbp))
    movq    -24(%rbp), %rax
    movq    -32(%rbp), %rcx
    cmpq    %rcx, %rax
    cmovge  %rax, %rcx
    cmovgl  %rcx, %rax
    movq    %rax, -24(%rbp)
    movq    %rcx, -32(%rbp)

    # Round 3: (0,4), (1,5), (2,6), (3,7)
    # (e0, e4) = (%rdx, -8(%rbp))
    movq    -8(%rbp), %rax
    cmpq    %rax, %rdx
    cmovge  %rdx, %rax
    cmovgl  %rax, %rdx
    movq    %rax, -8(%rbp)
    # (e1, e5) = (%r9, -16(%rbp))
    movq    -16(%rbp), %rax
    cmpq    %rax, %r9
    cmovge  %r9, %rax
    cmovgl  %rax, %r9
    movq    %rax, -16(%rbp)
    # (e2, e6) = (%r10, -24(%rbp))
    movq    -24(%rbp), %rax
    cmpq    %rax, %r10
    cmovge  %r10, %rax
    cmovgl  %rax, %r10
    movq    %rax, -24(%rbp)
    # (e3, e7) = (%r11, -32(%rbp))
    movq    -32(%rbp), %rax
    cmpq    %rax, %r11
    cmovge  %r11, %rax
    cmovgl  %rax, %r11
    movq    %rax, -32(%rbp)

    # Round 3 continued: (0,2), (1,3), (4,6), (5,7)
    # (e0, e2) = (%rdx, %r10)
    cmpq    %r10, %rdx
    cmovge  %rdx, %r10
    cmovgl  %r10, %rdx
    # (e1, e3) = (%r9, %r11)
    cmpq    %r11, %r9
    cmovge  %r9, %r11
    cmovgl  %r11, %r9
    # (e4, e6) = (-8(%rbp), -24(%rbp))
    movq    -8(%rbp), %rax
    movq    -24(%rbp), %rcx
    cmpq    %rcx, %rax
    cmovge  %rax, %rcx
    cmovgl  %rcx, %rax
    movq    %rax, -8(%rbp)
    movq    %rcx, -24(%rbp)
    # (e5, e7) = (-16(%rbp), -32(%rbp))
    movq    -16(%rbp), %rax
    movq    -32(%rbp), %rcx
    cmpq    %rcx, %rax
    cmovge  %rax, %rcx
    cmovgl  %rcx, %rax
    movq    %rax, -16(%rbp)
    movq    %rcx, -32(%rbp)

    # Round 3 continued: (0,1), (2,3), (4,5), (6,7)
    # (e0, e1) = (%rdx, %r9)
    cmpq    %r9, %rdx
    cmovge  %rdx, %r9
    cmovgl  %r9, %rdx
    # (e2, e3) = (%r10, %r11)
    cmpq    %r11, %r10
    cmovge  %r10, %r11
    cmovgl  %r11, %r10
    # (e4, e5) = (-8(%rbp), -16(%rbp))
    movq    -8(%rbp), %rax
    movq    -16(%rbp), %rcx
    cmpq    %rcx, %rax
    cmovge  %rax, %rcx
    cmovgl  %rcx, %rax
    movq    %rax, -8(%rbp)
    movq    %rcx, -16(%rbp)
    # (e6, e7) = (-24(%rbp), -32(%rbp))
    movq    -24(%rbp), %rax
    movq    -32(%rbp), %rcx
    cmpq    %rcx, %rax
    cmovge  %rax, %rcx
    cmovgl  %rcx, %rax
    movq    %rax, -24(%rbp)
    movq    %rcx, -32(%rbp)

    # Store back
    movq    %rdx,    0(%r8)
    movq    %r9,     8(%r8)
    movq    %r10,   16(%r8)
    movq    %r11,   24(%r8)
    movq    -8(%rbp),  32(%r8)
    movq    -16(%rbp), 40(%r8)
    movq    -24(%rbp), 48(%r8)
    movq    -32(%rbp), 56(%r8)

    # Advance to next group
    addq    $64, %r8          # 8 * 8 bytes
    decq    %rcx
    jnz     .Lgroup_loop

.Ldone:
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %rdx
    popq    %rcx
    popq    %rbx
    popq    %rbp
    ret

    .section .note.GNU-stack,"",%progbits
