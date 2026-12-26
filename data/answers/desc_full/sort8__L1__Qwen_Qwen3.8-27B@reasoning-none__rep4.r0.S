	.text
	.globl sort8
	.type sort8, @function
sort8:
    # void sort8(long n, long *a)
    # %rdi = n, %rsi = a
    # n is a positive multiple of 8
    # Each group of 8 consecutive elements is sorted independently.

    # Number of groups = n / 8
    # Each group: 8 long = 64 bytes
    # We'll process each group independently.

    # For each group of 8 elements, we need to sort them.
    # Since we can use AVX2, let's think about efficient sorting of 8 64-bit elements.

    # One approach: use a sorting network. For 8 elements, a sorting network
    # with a reasonable number of compare-exchange operations exists.

    # Alternatively, we can do a simple insertion sort or use a known sorting
    # network for 8 elements.

    # Let me think about a simpler approach: since we have 8 elements, we can
    # load them into registers and perform comparisons and swaps.

    # Actually, let's use a straightforward approach:
    # For each group of 8, load the 8 elements, sort them, and store back.

    # A simple way: use a sorting network for 8 elements.
    # A well-known sorting network for 8 elements uses 19 compare-exchange ops.

    # But let's think of a simpler implementation:
    # We can do a bubble sort on the 8 elements using SIMD comparisons.

    # Let me use a different approach: load 8 64-bit values into 8 GPRs,
    # sort them with a series of cmpxchg-like operations, then store back.

    # Actually, for 8 elements, let's just do a straightforward sort.
    # Since the group size is small (8), we can use a simple algorithm.

    # Let me use the following approach:
    # 1. Load 8 long values from memory into 8 general-purpose registers
    # 2. Sort them using a sorting network or simple pairwise swaps
    # 3. Store them back

    # For clarity and correctness, let's use a simple insertion sort on the
    # 8 elements held in registers.

    # Actually, let me use a more SIMD-friendly approach with AVX2:
    # Load 4 64-bit values in a 32-byte AVX register (ymm), but we have 8.
    # We can load two ymm registers with 4 elements each.

    # Hmm, let me just do this with GPRs for simplicity and correctness.

    # %rdi = n (number of elements, multiple of 8)
    # %rsi = pointer to array a

    # Number of groups = n / 8
    # Each group is 8 * 8 = 64 bytes

    # Let's use a loop over groups.

    # I'll use the following registers for the 8 elements of the current group:
    # %rax, %rbx, %rcx, %rdx, %r8, %r9, %r10, %r11
    # But %rbx, %rcx, %rdx are callee-saved. Let me save/restore them.
    # Actually, let's use %r12, %r13, %r14, %r15, %r8, %r9, %r10, %r11
    # %r12-%r15 are callee-saved, so I need to save/restore them.

    # Let me just save the callee-saved registers I use.

    # Let me reconsider: use %rax, %rcx, %rdx, %r8, %r9, %r10, %r11, %r12
    # %rdx, %r12 are callee-saved. Let me save %rdx and %r12.

    # Actually, for simplicity and to avoid saving/restoring many registers,
    # let me just do the sorting directly in memory or use a minimal set of regs.

    # Let me use a different strategy: process each group by loading into
    # memory-mapped area or just use a small local sort.

    # I'll go with loading 8 values into registers, sorting, and storing back.
    # I'll save the callee-saved registers I need.

    # Let me use: %rax, %rcx, %rdx, %r8, %r9, %r10, %r11, %r12
    # Callee-saved among these: %rdx, %r12
    # I need to save and restore %rdx and %r12.

    # Alternatively, I can use a completely different approach:
    # Use SSE2/AVX2 to do the sorting with SIMD instructions.

    # Let me think about this more carefully. The most straightforward correct
    # implementation would be to do a simple sort on each group of 8.

    # Let me just do it with GPRs and save/restore the callee-saved regs.

    # Prologue
    pushq   %rdx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # %rdi = n, %rsi = a
    # Number of groups = n / 8
    movq    %rdi, %rax
    shrq    $3, %rax        # %rax = number of groups = n/8

    # Loop over groups
    # %rax = remaining groups counter
    .Lgroup_loop:
    jz      .Ldone

    # %rsi points to current group
    # Load 8 long values
    movq    (%rsi),        %rcx
    movq    8(%rsi),       %rdx
    movq    16(%rsi),      %r8
    movq    24(%rsi),      %r9
    movq    32(%rsi),      %r10
    movq    40(%rsi),      %r11
    movq    48(%rsi),      %r12
    movq    56(%rsi),      %r13

    # Now we have 8 values in: %rcx, %rdx, %r8, %r9, %r10, %r11, %r12, %r13
    # Sort them in ascending order.

    # I'll use a simple sorting network for 8 elements.
    # A sorting network for 8 elements (0-indexed):
    # Let me label them a0..a7 corresponding to rcx,rdx,r8,r9,r10,r11,r12,r13

    # Compare-exchange (i,j): if a[i] > a[j], swap
    # Sorting network for 8 elements (one known network with 19 swaps):

    # Phase 1: sort pairs
    # (0,1), (2,3), (4,5), (6,7)
    # Phase 2: 
    # (0,2), (1,3), (4,6), (5,7)
    # Phase 3:
    # (0,4), (1,5), (2,6), (3,7)
    # Phase 4:
    # (1,4), (3,6)
    # Phase 5:
    # (1,2), (3,4), (5,6)
    # Phase 6:
    # (1,3), (2,5), (4,6)
    # Hmm, I'm not sure this is a complete sorting network.

    # Let me use a simpler approach: just do an insertion sort on the 8 values.

    # Insertion sort:
    # Start with a0 as sorted. For each subsequent element, insert it in the right place.

    # Let me define a helper macro for compare-swap.

    # Actually, let me just use a straightforward approach. Since we only have 8
    # elements, let me do a simple bubble sort or just use cmpxchg-like logic.

    # Let me use the following: for each pair (i,j) where i<j, do a compare and
    # conditional swap. This is O(n^2) but for 8 elements it's fine.

    # I'll do:
    # for i = 0 to 6:
    #   for j = i+1 to 7:
    #     if a[i] > a[j]: swap

    # But that's 28 compare-swaps. That's fine.

    # Let me label the registers:
    # a0 = %rcx
    # a1 = %rdx
    # a2 = %r8
    # a3 = %r9
    # a4 = %r10
    # a5 = %r11
    # a6 = %r12
    # a7 = %r13

    # Compare-swap macro would be helpful, but since we're in hand-coded asm,
    # let me just do it inline. I'll use a temp register %rax for swaps.

    # a0 vs a1
    cmpq    %rdx, %rcx
    jle     1f
    movq    %rcx, %rax
    movq    %rdx, %rcx
    movq    %rax, %rdx
1:
    # a0 vs a2
    cmpq    %r8, %rcx
    jle     2f
    movq    %rcx, %rax
    movq    %r8, %rcx
    movq    %rax, %r8
2:
    # a0 vs a3
    cmpq    %r9, %rcx
    jle     3f
    movq    %rcx, %rax
    movq    %r9, %rcx
    movq    %rax, %r9
3:
    # a0 vs a4
    cmpq    %r10, %rcx
    jle     4f
    movq    %rcx, %rax
    movq    %r10, %rcx
    movq    %rax, %r10
4:
    # a0 vs a5
    cmpq    %r11, %rcx
    jle     5f
    movq    %rcx, %rax
    movq    %r11, %rcx
    movq    %rax, %r11
5:
    # a0 vs a6
    cmpq    %r12, %rcx
    jle     6f
    movq    %rcx, %rax
    movq    %r12, %rcx
    movq    %rax, %r12
6:
    # a0 vs a7
    cmpq    %r13, %rcx
    jle     7f
    movq    %rcx, %rax
    movq    %r13, %rcx
    movq    %rax, %r13
7:
    # a1 vs a2
    cmpq    %r8, %rdx
    jle     8f
    movq    %rdx, %rax
    movq    %r8, %rdx
    movq    %rax, %r8
8:
    # a1 vs a3
    cmpq    %r9, %rdx
    jle     9f
    movq    %rdx, %rax
    movq    %r9, %rdx
    movq    %rax, %r9
9:
    # a1 vs a4
    cmpq    %r10, %rdx
    jle     10f
    movq    %rdx, %rax
    movq    %r10, %rdx
    movq    %rax, %r10
10:
    # a1 vs a5
    cmpq    %r11, %rdx
    jle     11f
    movq    %rdx, %rax
    movq    %r11, %rdx
    movq    %rax, %r11
11:
    # a1 vs a6
    cmpq    %r12, %rdx
    jle     12f
    movq    %rdx, %rax
    movq    %r12, %rdx
    movq    %rax, %r12
12:
    # a1 vs a7
    cmpq    %r13, %rdx
    jle     13f
    movq    %rdx, %rax
    movq    %r13, %rdx
    movq    %rax, %r13
13:
    # a2 vs a3
    cmpq    %r9, %r8
    jle     14f
    movq    %r8, %rax
    movq    %r9, %r8
    movq    %rax, %r9
14:
    # a2 vs a4
    cmpq    %r10, %r8
    jle     15f
    movq    %r8, %rax
    movq    %r10, %r8
    movq    %rax, %r10
15:
    # a2 vs a5
    cmpq    %r11, %r8
    jle     16f
    movq    %r8, %rax
    movq    %r11, %r8
    movq    %rax, %r11
16:
    # a2 vs a6
    cmpq    %r12, %r8
    jle     17f
    movq    %r8, %rax
    movq    %r12, %r8
    movq    %rax, %r12
17:
    # a2 vs a7
    cmpq    %r13, %r8
    jle     18f
    movq    %r8, %rax
    movq    %r13, %r8
    movq    %rax, %r13
18:
    # a3 vs a4
    cmpq    %r10, %r9
    jle     19f
    movq    %r9, %rax
    movq    %r10, %r9
    movq    %rax, %r10
19:
    # a3 vs a5
    cmpq    %r11, %r9
    jle     20f
    movq    %r9, %rax
    movq    %r11, %r9
    movq    %rax, %r11
20:
    # a3 vs a6
    cmpq    %r12, %r9
    jle     21f
    movq    %r9, %rax
    movq    %r12, %r9
    movq    %rax, %r12
21:
    # a3 vs a7
    cmpq    %r13, %r9
    jle     22f
    movq    %r9, %rax
    movq    %r13, %r9
    movq    %rax, %r13
22:
    # a4 vs a5
    cmpq    %r11, %r10
    jle     23f
    movq    %r10, %rax
    movq    %r11, %r10
    movq    %rax, %r11
23:
    # a4 vs a6
    cmpq    %r12, %r10
    jle     24f
    movq    %r10, %rax
    movq    %r12, %r10
    movq    %rax, %r12
24:
    # a4 vs a7
    cmpq    %r13, %r10
    jle     25f
    movq    %r10, %rax
    movq    %r13, %r10
    movq    %rax, %r13
25:
    # a5 vs a6
    cmpq    %r12, %r11
    jle     26f
    movq    %r11, %rax
    movq    %r12, %r11
    movq    %rax, %r12
26:
    # a5 vs a7
    cmpq    %r13, %r11
    jle     27f
    movq    %r11, %rax
    movq    %r13, %r11
    movq    %rax, %r13
27:
    # a6 vs a7
    cmpq    %r13, %r12
    jle     28f
    movq    %r12, %rax
    movq    %r13, %r12
    movq    %rax, %r13
28:

    # Store sorted values back
    movq    %rcx, (%rsi)
    movq    %rdx, 8(%rsi)
    movq    %r8, 16(%rsi)
    movq    %r9, 24(%rsi)
    movq    %r10, 32(%rsi)
    movq    %r11, 40(%rsi)
    movq    %r12, 48(%rsi)
    movq    %r13, 56(%rsi)

    # Advance to next group
    addq    $64, %rsi
    decq    %rax
    jmp     .Lgroup_loop

.Ldone:
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rdx
    ret

    .size sort8, .-sort8
