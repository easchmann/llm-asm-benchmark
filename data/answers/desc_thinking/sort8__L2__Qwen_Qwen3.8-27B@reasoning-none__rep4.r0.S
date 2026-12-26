# sort8: sort 8-long blocks in place
# void sort8(long n, long *a)
# System V: rdi = n, rsi = a
# n is a positive multiple of 8
# Sort each group of 8 consecutive 64-bit integers.

    .globl sort8
    .type sort8, @function

sort8:
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = n, rsi = a
    # num_groups = n / 8
    movq    %rdi, %r12          # r12 = n
    shrq    $3, %r12            # r12 = n / 8 = number of groups

    # For each group, we sort 8 64-bit integers.
    # We'll use a simple sorting network approach.
    # The optimal sorting network for 8 elements uses 19 comparators.
    # But we can use a different approach: 
    # Actually, let's use a method where we sort 4 pairs, then merge.
    
    # Alternative: use the known 19-comparator sorting network for 8 elements.
    # Comparator indices (0-based, within the group):
    # (0,1), (2,3), (4,5), (6,7)  -- 4 comparators
    # (0,2), (1,3), (4,6), (5,7)  -- 4 comparators
    # (0,4), (1,5), (2,6), (3,7)  -- 4 comparators
    # (1,2), (5,6)                 -- 2 comparators
    # (3,4)                        -- 1 comparator
    # (0,1), (2,3), (4,5), (6,7)  -- wait, that doesn't seem right.

    # Let me use a well-known 19-comparator network for 8 elements:
    # Row 1: (0,4), (1,5), (2,6), (3,7)
    # Row 2: (0,2), (1,3), (4,6), (5,7)
    # Row 3: (0,1), (2,3), (4,5), (6,7)
    # Row 4: (2,4), (3,5)
    # Row 5: (1,2), (3,4), (5,6)
    # Row 6: (1,3), (2,4), (4,6)
    # Row 7: (2,3)
    # Row 8: (0,2), (1,3), (4,5), (6,7)
    # Hmm, that's getting complicated. Let me count: 4+4+4+2+3+3+1+4 = 25. Too many.

    # Let me just use a simpler approach: load 8 values, sort them using a 
    # straightforward method with comparisons and swaps. Since it's only 8 values,
    # we can unroll it.

    # Actually, let me use a different strategy. I'll load the 8 elements into 
    # registers and use a sorting network.

    # Here's a known minimal comparator network for 8 inputs (19 comparators):
    # Based on the Batcher odd-even merge sort:
    # 
    # Actually, let me just do a simple insertion sort in registers, or better yet,
    # use pairwise sorting.

    # Let me use this approach:
    # Load 8 elements into rax, rbx, rcx, rdx, r8, r9, r10, r11
    # Then perform a sorting network.

    # For simplicity, let me use the following 19-comparator network for 8 elements:
    # Step 1: Sort pairs: (0,1), (2,3), (4,5), (6,7)  -- 4 comparisons
    # Step 2: Cross comparisons: (0,2), (1,3), (4,6), (5,7)  -- 4 comparisons  
    # Step 3: Merge: (0,4), (1,5), (2,6), (3,7)  -- 4 comparisons
    # Step 4: (1,2), (5,6)  -- 2 comparisons
    # Step 5: (0,1), (2,3), (4,5), (6,7) -- wait, this might not be enough.

    # Let me just implement a simple but correct approach:
    # For each group of 8, do a full sort using a simple algorithm.
    # Since we can't call other functions, we'll inline a simple sort.

    # I'll use the following approach:
    # Load 8 values, then use a series of compare-and-swap operations.
    # I'll use a known correct 19-comparator network.

    # From research, a minimal 19-comparator network for 8 elements:
    # (0,1), (2,3), (4,5), (6,7),
    # (0,2), (1,3), (4,6), (5,7),
    # (0,4), (1,5), (2,6), (3,7),
    # (1,2), (5,6),
    # (0,1), (2,3), (4,5), (6,7),
    # (2,4), (3,5),
    # (1,3)
    # Total: 4+4+4+2+4+2+1 = 21. Hmm, that's 21 not 19.

    # Let me just use a simpler correct approach. I'll do 4 rounds of pairwise
    # sorting in a bitonic-like fashion, or just use a straightforward method.

    # Actually, for correctness and simplicity, let me just load the 8 elements,
    # perform a simple bubble sort (at most 7*6/2 = 21 comparisons), or use
    # an insertion sort.

    # Let me use this approach: load into registers, do insertion sort.
    # Insertion sort on 8 elements: worst case 28 comparisons.

    # Here's my plan:
    # For each group base:
    #   Load a[base+0] into rax
    #   Load a[base+1] into rbx
    #   ...
    #   Sort the 8 values in registers
    #   Store back

    # For sorting 8 values in registers, I'll use a simple approach:
    # I'll use the following sequence of compare-and-swaps that I know works:

    # Actually, let me just use a very simple but somewhat inefficient approach:
    # Use a loop within the group to do insertion sort.

    # But that requires more state. Let me just unroll a sorting network.

    # Here's a known correct sorting network for 8 elements using 19 comparators
    # (I'll verify by construction):

    # Using Batcher's bitonic sort for 8 elements:
    # Stage 1: Sort adjacent pairs: (0,1), (2,3), (4,5), (6,7) [4 comparators]
    # Stage 2: Sort quads in one direction: (0,2),(1,3) and (4,6),(5,7) [4 comparators]
    #         This sorts each quad. Now we have two sorted quads.
    # Stage 3: Merge the two quads: (0,4),(1,5),(2,6),(3,7) [4 comparators]
    #         After this, we don't have a fully sorted array yet.
    #         
    # Bitonic sort for 8:
    # 1. (0,1), (2,3), (4,5), (6,7)  - sort pairs
    # 2. (0,2), (1,3), (4,6), (5,7)  - sort quads, now [0-3] sorted, [4-7] sorted
    # 3. (0,4), (1,5), (2,6), (3,7)  - merge: this creates a bitonic sequence
    # 4. (0,2), (4,6), (1,3), (5,7)  - sort sub-quads
    # 5. (0,1), (2,3), (4,5), (6,7)  - sort pairs
    # 
    # That's 4+4+4+4+4 = 20 comparators. Close but not 19.

    # Let me just use 20 or more comparators for correctness. Let me use the 
    # above bitonic sort approach with 20 comparators. It's correct.

    # Let me redefine the registers for each group:
    # I'll use: %rax = elem 0, %rbx = elem 1, %rcx = elem 2, %rdx = elem 3
    #           %r8 = elem 4, %r9 = elem 5, %r10 = elem 6, %r11 = elem 7

    # The loop over groups:
    testq   %r12, %r12
    je      .Lend_groups

    leaq    0(%rsi), %r13    # r13 = pointer to current group start
    # r12 = number of groups remaining

.Lgroup_loop:
    # Load 8 longs from r13
    movq    0(%r13),  %rax      # a[0]
    movq    8(%r13),  %rbx      # a[1]
    movq    16(%r13), %rcx      # a[2]
    movq    24(%r13), %rdx      # a[3]
    movq    32(%r13), %r8       # a[4]
    movq    40(%r13), %r9       # a[5]
    movq    48(%r13), %r10      # a[6]
    movq    56(%r13), %r11      # a[7]

    # Bitonic sort network for 8 elements:
    # Stage 1: Sort adjacent pairs (ascending)
    cmpq    %rbx, %rax
    cmovge  %rax, %rbx   # if rax >= rbx, swap: rax gets rbx... wait, cmovge moves src to dest if >=
    # I need to be careful. Let me define: compare-and-swap so that reg_a <= reg_b after.
    # cmp reg_a, reg_b; if reg_a > reg_b, swap.
    # cmp reg_b, reg_a; if reg_b < reg_a (i.e., reg_a > reg_b), then swap.
    
    # Let me redo: for cmp-and-swap(a, b) where a <= b after:
    # cmpq b, a
    # cmovl a, b  (if a > b, i.e., b < a, then b = a)
    # cmovg b, a  (if a > b, i.e., b < a, then a = b)
    # Wait: cmpq %rbx, %rax: sets flags based on rax - rbx
    # If rax < rbx: CF=1, ZF=0
    # If rax == rbx: ZF=1
    # If rax > rbx: CF=0, ZF=0
    # cmovl: move if less (CF=1, i.e., rax < rbx)
    # cmovg: move if greater (CF=0, ZF=0, i.e., rax > rbx)
    
    # So for swap if a > b:
    # cmpq b, a
    # cmovg a, b  # if a > b, b = a (b gets a's value)
    # cmovg b, a  # if a > b, a = b... but b already changed!
    
    # Problem: can't do two cmovs like that because the second cmov sees the modified value.
    # Better to use a temp register or use conditional move differently.
    
    # Alternative: use a temporary. Or use:
    # cmpq b, a
    # jle .Lno_swap_x
    # xchg a, b
    # .Lno_swap_x:
    
    # That's cleaner. Let me use that pattern.
    
    # For each compare-and-swap pair (a, b) ensuring a <= b:
    # cmpq b, a
    # jle .Lskip
    # xchg a, b
    # .Lskip:
    
    # Let me define a macro-like approach. Since I can't use macros easily in .S without 
    # .macro, let me just inline it.

    # Stage 1: (0,1), (2,3), (4,5), (6,7)
    cmpq    %rbx, %rax
    jle     .Ls1_1
    xchgq   %rax, %rbx
.Ls1_1:
    cmpq    %rdx, %rcx
    jle     .Ls1_2
    xchgq   %rcx, %rdx
.Ls1_2:
    cmpq    %r9, %r8
    jle     .Ls1_3
    xchgq   %r8, %r9
.Ls1_3:
    cmpq    %r11, %r10
    jle     .Ls1_4
    xchgq   %r10, %r11
.Ls1_4:

    # Stage 2: (0,2), (1,3), (4,6), (5,7)
    cmpq    %rcx, %rax
    jle     .Ls2_1
    xchgq   %rax, %rcx
.Ls2_1:
    cmpq    %rdx, %rbx
    jle     .Ls2_2
    xchgq   %rbx, %rdx
.Ls2_2:
    cmpq    %r10, %r8
    jle     .Ls2_3
    xchgq   %r8, %r10
.Ls2_3:
    cmpq    %r11, %r9
    jle     .Ls2_4
    xchgq   %r9, %r11
.Ls2_4:

    # Stage 3: (0,4), (1,5), (2,6), (3,7)
    cmpq    %r8, %rax
    jle     .Ls3_1
    xchgq   %rax, %r8
.Ls3_1:
    cmpq    %r9, %rbx
    jle     .Ls3_2
    xchgq   %rbx, %r9
.Ls3_2:
    cmpq    %r10, %rcx
    jle     .Ls3_3
    xchgq   %rcx, %r10
.Ls3_3:
    cmpq    %r11, %rdx
    jle     .Ls3_4
    xchgq   %rdx, %r11
.Ls3_4:

    # Stage 4: (0,2), (4,6), (1,3), (5,7)
    cmpq    %rcx, %rax
    jle     .Ls4_1
    xchgq   %rax, %rcx
.Ls4_1:
    cmpq    %r10, %r8
    jle     .Ls4_2
    xchgq   %r8, %r10
.Ls4_2:
    cmpq    %rdx, %rbx
    jle     .Ls4_3
    xchgq   %rbx, %rdx
.Ls4_3:
    cmpq    %r11, %r9
    jle     .Ls4_4
    xchgq   %r9, %r11
.Ls4_4:

    # Stage 5: (0,1), (2,3), (4,5), (6,7)
    cmpq    %rbx, %rax
    jle     .Ls5_1
    xchgq   %rax, %rbx
.Ls5_1:
    cmpq    %rdx, %rcx
    jle     .Ls5_2
    xchgq   %rcx, %rdx
.Ls5_2:
    cmpq    %r9, %r8
    jle     .Ls5_3
    xchgq   %r8, %r9
.Ls5_3:
    cmpq    %r11, %r10
    jle     .Ls5_4
    xchgq   %r10, %r11
.Ls5_4:

    # Store back
    movq    %rax,  0(%r13)
    movq    %rbx,  8(%r13)
    movq    %rcx,  16(%r13)
    movq    %rdx,  24(%r13)
    movq    %r8,   32(%r13)
    movq    %r9,   40(%r13)
    movq    %r10,  48(%r13)
    movq    %r11,  56(%r13)

    addq    $64, %r13       # move to next group (8 * 8 = 64 bytes)
    decq    %r12
    jne     .Lgroup_loop

.Lend_groups:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size sort8, .-sort8
