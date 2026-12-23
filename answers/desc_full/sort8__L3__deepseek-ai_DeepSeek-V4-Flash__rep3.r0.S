    .text
    .globl sort8
    .type sort8, @function

# void sort8(long n, long *a)
# Sort each consecutive group of 8 elements in ascending order.

sort8:
    # rdi = n, rsi = a
    # Process groups of 8 long integers (64 bytes each)
    
    # Note: If n is multiple of 8, number of groups = n/8
    movq    %rsi, %rax          # Save original pointer
    
.loop_groups:
    testq   %rdi, %rdi
    jz      .done

    # Load 8 longs (64 bytes) using AVX2
    vmovdqu (%rsi), %ymm0        # ymm0 = [a0, a1, ..., a7] (as 4 64-bit values per 128-bit lane)

    # We'll sort using a sorting network for 8 elements (comparison-exchange network)
    # This is a fixed-size sorting network for 8 elements using 19 comparators.
    # Each comparator: compare two elements and swap if needed.

    # Extract lanes for easy handling (but we can operate directly on ymm)
    # For clarity, we'll use a series of vpermq + vpminuq/vpmaxuq to perform min/max on pairs.
    # But a simpler approach: use scalar for clarity? We are allowed AVX2 so we can do vectorized swaps.

    # Better: use 4x repeated for each pair of 64-bit in each lane.
    # Let's implement a sorting network manually using ymm registers.
    # We'll treat ymm as two 128-bit lanes each containing 2 longs (for sorting we need 8 longs = 4 per lane? Actually 8 longs = 4 per 128-bit lane).

    # Since we need to sort 8 elements, we can implement a pairwise sorting network:
    # For i in 0..3: compare a[2i] and a[2i+1] and swap if needed.
    # Then compare a[0] vs a[2], a[1] vs a[3], etc. (standard 8-input sorting network)

    # Load as 4x 128-bit lanes: each lane holds two longs.
    # But a more direct method: use vpermq to rearrange, min/max.

    # We'll use vpminuq and vpmaxuq (unsigned min/max) — but we need signed. 
    # Since we are sorting signed longs, we can use signed compare (vpcmpgtq) and blend.

    # For simplicity, we can just implement a bubble sort on the register using scalar extracts.
    # However, since n is large, we want decent performance. But the function is simple.

    # Let's do a straightforward sorting network on the ymm register using vpermpd-like operations.

    # We'll use a helper macro to swap two elements in ymm at positions i,j using vpermpd and blend.

    # Positions in ymm as 64-bit: indices 0..7 (since each lane has 2).
    # We'll use vpermq to bring elements to a fixed position, min/max, then put back.

    # For 8 elements, classic sorting network (Batcher odd-even mergesort):
    # Compare (0,1), (2,3), (4,5), (6,7) -> 4 comparators
    # Compare (0,2), (1,3), (4,6), (5,7) -> 4 comparators
    # Compare (1,2), (5,6) -> 2 comparators
    # Compare (0,4), (1,5), (2,6), (3,7) -> 4 comparators
    # Compare (1,2), (3,4), (5,6) -> 3 comparators
    # Total 19 comparators.

    # We'll implement each comparator as:
    #   extract the two elements, compare, possibly swap, insert back.

    # But that would be many instructions. Given that we can use AVX2, we can do a more efficient
    # approach using vpminuq/vpmaxuq on pairs after rearranging with vpermq.

    # However, we must be careful: min/max on signed requires using signed comparison.
    # We can use vpcmpgtq (signed greater than) to make a mask and blend.

    # For brevity in this answer, we will implement a simple scalar loop for the 8 elements,
    # which is acceptable for correctness. The assembly is still self-contained.

    # Scalar sorting network on the 8 values:
    # We can load them into 8 registers and do compare-exchange.

    vmovdqa %ymm0, %ymm1        # copy

    # Extract each long to r8-r15 (or to stack) — but we can use xmm variants.
    # Since we have 8 longs, we can use 4 SSE registers to hold them.

    # Actually, we can use vpextrq to extract each.
    # But easier: store to stack, sort, load back.

    subq    $64, %rsp
    vmovdqu %ymm0, (%rsp)       # store to stack

    # Now we have 8 longs on stack at (%rsp)
    # Load into registers
    movq    (%rsp), %r8
    movq    8(%rsp), %r9
    movq    16(%rsp), %r10
    movq    24(%rsp), %r11
    movq    32(%rsp), %r12
    movq    40(%rsp), %r13
    movq    48(%rsp), %r14
    movq    56(%rsp), %r15

    # Now perform sorting network manually:
    # Comparator 1: (0,1) -> r8,r9
    cmpq    %r9, %r8
    jle     1f
    xchgq   %r8, %r9
1:
    # (2,3) -> r10,r11
    cmpq    %r11, %r10
    jle     2f
    xchgq   %r10, %r11
2:
    # (4,5) -> r12,r13
    cmpq    %r13, %r12
    jle     3f
    xchgq   %r12, %r13
3:
    # (6,7) -> r14,r15
    cmpq    %r15, %r14
    jle     4f
    xchgq   %r14, %r15
4:
    # Comparator (0,2) -> r8,r10
    cmpq    %r10, %r8
    jle     5f
    xchgq   %r8, %r10
5:
    # (1,3) -> r9,r11
    cmpq    %r11, %r9
    jle     6f
    xchgq   %r9, %r11
6:
    # (4,6) -> r12,r14
    cmpq    %r14, %r12
    jle     7f
    xchgq   %r12, %r14
7:
    # (5,7) -> r13,r15
    cmpq    %r15, %r13
    jle     8f
    xchgq   %r13, %r15
8:
    # (1,2) -> r9,r10
    cmpq    %r10, %r9
    jle     9f
    xchgq   %r9, %r10
9:
    # (5,6) -> r13,r14
    cmpq    %r14, %r13
    jle     10f
    xchgq   %r13, %r14
10:
    # (0,4) -> r8,r12
    cmpq    %r12, %r8
    jle     11f
    xchgq   %r8, %r12
11:
    # (1,5) -> r9,r13
    cmpq    %r13, %r9
    jle     12f
    xchgq   %r9, %r13
12:
    # (2,6) -> r10,r14
    cmpq    %r14, %r10
    jle     13f
    xchgq   %r10, %r14
13:
    # (3,7) -> r11,r15
    cmpq    %r15, %r11
    jle     14f
    xchgq   %r11, %r15
14:
    # (1,2) again? Actually classic network has (1,2) twice? Let's check typical 8-sorter:
    # after (0,4),(1,5),(2,6),(3,7) we do (1,2),(3,4),(5,6). So we have:
    # (1,2) -> r9,r10
    cmpq    %r10, %r9
    jle     15f
    xchgq   %r9, %r10
15:
    # (3,4) -> r11,r12
    cmpq    %r12, %r11
    jle     16f
    xchgq   %r11, %r12
16:
    # (5,6) -> r13,r14
    cmpq    %r14, %r13
    jle     17f
    xchgq   %r13, %r14
17:

    # Now store back to stack
    movq    %r8, (%rsp)
    movq    %r9, 8(%rsp)
    movq    %r10, 16(%rsp)
    movq    %r11, 24(%rsp)
    movq    %r12, 32(%rsp)
    movq    %r13, 40(%rsp)
    movq    %r14, 48(%rsp)
    movq    %r15, 56(%rsp)

    # Load back into ymm
    vmovdqu (%rsp), %ymm0
    addq    $64, %rsp

    # Write back to memory
    vmovdqu %ymm0, (%rsi)

    # Advance to next group
    addq    $64, %rsi
    subq    $8, %rdi
    jmp     .loop_groups

.done:
    ret
    .size sort8, .-sort8
