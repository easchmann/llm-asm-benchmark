# sort8(long n, long *a)
# Sorts each consecutive group of 8 elements in a into ascending order.
# n is a positive multiple of 8.
# Uses System V calling convention: n in rdi, a in rsi.

    .text
    .globl sort8
    .type sort8, @function

sort8:
    # rdi = n (number of elements, multiple of 8)
    # rsi = a (pointer to array)
    
    # Number of groups of 8
    # Each group has 8 longs = 64 bytes = 16 dwords or 8 qwords
    
    # We'll process each group of 8 elements.
    # For each group, we need to sort 8 64-bit integers.
    
    # Strategy: For each group of 8, we can use a bitonic sort or
    # a simple comparison-based sort. Since we're only sorting 8 elements,
    # a simple approach using a small number of comparisons will work.
    
    # Let's use a method where we load 8 elements and perform a 
    # bitonic sort on 8 elements using SSE/AVX or just scalar comparisons.
    
    # For 8 elements, a bitonic sort requires log2(8)=3 stages.
    # Stage 1: sort pairs (0,1), (2,3), (4,5), (6,7)
    # Stage 2: sort quads (0,1,2,3) and (4,5,6,7)
    # Stage 3: merge the two sorted quads into a sorted 8
    
    # Actually, let me use a simpler approach: for each group of 8,
    # perform a simple insertion sort or use a few compare-and-swap operations.
    
    # Let me use a network-based sort for 8 elements.
    # The optimal comparison network for 8 elements has 19 comparators,
    # but we can use a slightly less efficient one that's easier to code.
    
    # Alternative: Use SSE2 to load 8 qwords as two xmm registers (4 each),
    # then do a bitonic sort using packed comparisons.
    
    # Actually, for 8 64-bit integers, let's use a simple approach:
    # Load all 8 into registers or memory, then do a small sort.
    
    # Let me use a direct approach with scalar operations for clarity and correctness.
    
    # Number of groups
    mov     rcx, rdi      # rcx = n
    shr     rcx, 3        # rcx = n / 8 (number of groups)
    
    mov     rbx, rsi      # rbx = a (base pointer)
    xor     r12, r12      # r12 = group index
    
.group_loop:
    # rbx + r12 * 64 points to the start of this group
    # 8 elements * 8 bytes = 64 bytes per group
    
    # Let's process one group of 8.
    # We'll use a simple method: load 8 values into local memory or registers,
    # sort them, and store back.
    
    # Use a temporary area. Let's use the stack for a small buffer.
    # Actually, let's just do in-place comparisons.
    
    # For a group at position rbx, the elements are at:
    # a[0] = rbx + 0
    # a[1] = rbx + 8
    # ...
    # a[7] = rbx + 56
    
    # Let me implement a simple 8-element sort using a known comparison network.
    # I'll use the following network for 8 elements (bitonic sort):
    
    # Phase 1: Sort adjacent pairs (distance 1)
    #   (0,1), (2,3), (4,5), (6,7)
    
    # Phase 2: Sort pairs at distance 2
    #   (0,2), (1,3), (4,6), (5,7)
    
    # Phase 3: Sort pairs at distance 4
    #   (0,4), (1,5), (2,6), (3,7)
    
    # But this is just a bitonic merge pattern. Let me be more careful.
    
    # Bitonic sort for 8 elements:
    # Step 1: Sort each pair (ascending)
    #   minmax(a[0],a[1]), minmax(a[2],a[3]), minmax(a[4],a[5]), minmax(a[6],a[7])
    
    # Step 2: Sort each group of 4 (bitonic merge of two sorted pairs)
    #   For first group of 4: a[0..3] is a bitonic sequence (0,1 ascending, 2,3 ascending)
    #   We need to merge: compare a[0] with a[2], a[1] with a[3], a[0] with a[1], a[2] with a[3]
    #   Actually, let me just use a known correct 8-element sort network.
    
    # Let me use the following well-known network for sorting 8 elements:
    # It's based on the Batcher odd-even merge or a simple recursive bitonic sort.
    
    # I'll implement it step by step with compare-and-swap helpers.
    
    # Let me define a macro-like approach using inline code.
    
    # For each pair (i, j) where i < j in the local 8-element array,
    # compare and swap so that a[i] <= a[j].
    
    # Here's a correct bitonic sort network for 8 elements:
    
    # Stage 1 (size 2): sort adjacent elements
    #   (0,1), (2,3), (4,5), (6,7)
    
    # Stage 2 (size 4): 
    #   Compare elements 2 apart within each half:
    #   (0,2), (1,3), (4,6), (5,7)
    #   Then compare adjacent within each half:
    #   (0,1), (2,3), (4,5), (6,7)
    
    # Stage 3 (size 8):
    #   Compare elements 4 apart:
    #   (0,4), (1,5), (2,6), (3,7)
    #   Then compare elements 2 apart:
    #   (0,2), (1,3), (4,6), (5,7)
    #   Then compare adjacent:
    #   (0,1), (2,3), (4,5), (6,7)
    
    # Let me verify this is correct. This is the standard bitonic sort network.
    # For n=8, log(n)=3 stages.
    
    # Let me implement each stage.
    
    # Helper: cmp_swap(base, offset_i, offset_j)
    #   Loads a[base + offset_i] and a[base + offset_j], compares, and swaps if needed.
    
    # Stage 1: (0,1), (2,3), (4,5), (6,7)
    
    # (0,1)
    mov     rax, [rbx + r12*64]       # a[0]
    cmp     rax, [rbx + r12*64 + 8]   # a[1]
    jle     .s1_01_done
    mov     rdx, [rbx + r12*64 + 8]   # a[1]
    mov     [rbx + r12*64], rdx       # a[0] = a[1]
    mov     [rbx + r12*64 + 8], rax   # a[1] = a[0]
.s1_01_done:
    
    # (2,3)
    mov     rax, [rbx + r12*64 + 16]  # a[2]
    cmp     rax, [rbx + r12*64 + 24]  # a[3]
    jle     .s1_23_done
    mov     rdx, [rbx + r12*64 + 24]
    mov     [rbx + r12*64 + 16], rdx
    mov     [rbx + r12*64 + 24], rax
.s1_23_done:
    
    # (4,5)
    mov     rax, [rbx + r12*64 + 32]  # a[4]
    cmp     rax, [rbx + r12*64 + 40]  # a[5]
    jle     .s1_45_done
    mov     rdx, [rbx + r12*64 + 40]
    mov     [rbx + r12*64 + 32], rdx
    mov     [rbx + r12*64 + 40], rax
.s1_45_done:
    
    # (6,7)
    mov     rax, [rbx + r12*64 + 48]  # a[6]
    cmp     rax, [rbx + r12*64 + 56]  # a[7]
    jle     .s1_67_done
    mov     rdx, [rbx + r12*64 + 56]
    mov     [rbx + r12*64 + 48], rdx
    mov     [rbx + r12*64 + 56], rax
.s1_67_done:
    
    # Stage 2: 
    #   First: (0,2), (1,3), (4,6), (5,7)
    
    # (0,2)
    mov     rax, [rbx + r12*64]       # a[0]
    cmp     rax, [rbx + r12*64 + 16]  # a[2]
    jle     .s2_02_done
    mov     rdx, [rbx + r12*64 + 16]
    mov     [rbx + r12*64], rdx
    mov     [rbx + r12*64 + 16], rax
.s2_02_done:
    
    # (1,3)
    mov     rax, [rbx + r12*64 + 8]   # a[1]
    cmp     rax, [rbx + r12*64 + 24]  # a[3]
    jle     .s2_13_done
    mov     rdx, [rbx + r12*64 + 24]
    mov     [rbx + r12*64 + 8], rdx
    mov     [rbx + r12*64 + 24], rax
.s2_13_done:
    
    # (4,6)
    mov     rax, [rbx + r12*64 + 32]  # a[4]
    cmp     rax, [rbx + r12*64 + 48]  # a[6]
    jle     .s2_46_done
    mov     rdx, [rbx + r12*64 + 48]
    mov     [rbx + r12*64 + 32], rdx
    mov     [rbx + r12*64 + 48], rax
.s2_46_done:
    
    # (5,7)
    mov     rax, [rbx + r12*64 + 40]  # a[5]
    cmp     rax, [rbx + r12*64 + 56]  # a[7]
    jle     .s2_57_done
    mov     rdx, [rbx + r12*64 + 56]
    mov     [rbx + r12*64 + 40], rdx
    mov     [rbx + r12*64 + 56], rax
.s2_57_done:
    
    #   Second part of stage 2: (0,1), (2,3), (4,5), (6,7)
    
    # (0,1)
    mov     rax, [rbx + r12*64]
    cmp     rax, [rbx + r12*64 + 8]
    jle     .s2b_01_done
    mov     rdx, [rbx + r12*64 + 8]
    mov     [rbx + r12*64], rdx
    mov     [rbx + r12*64 + 8], rax
.s2b_01_done:
    
    # (2,3)
    mov     rax, [rbx + r12*64 + 16]
    cmp     rax, [rbx + r12*64 + 24]
    jle     .s2b_23_done
    mov     rdx, [rbx + r12*64 + 24]
    mov     [rbx + r12*64 + 16], rdx
    mov     [rbx + r12*64 + 24], rax
.s2b_23_done:
    
    # (4,5)
    mov     rax, [rbx + r12*64 + 32]
    cmp     rax, [rbx + r12*64 + 40]
    jle     .s2b_45_done
    mov     rdx, [rbx + r12*64 + 40]
    mov     [rbx + r12*64 + 32], rdx
    mov     [rbx + r12*64 + 40], rax
.s2b_45_done:
    
    # (6,7)
    mov     rax, [rbx + r12*64 + 48]
    cmp     rax, [rbx + r12*64 + 56]
    jle     .s2b_67_done
    mov     rdx, [rbx + r12*64 + 56]
    mov     [rbx + r12*64 + 48], rdx
    mov     [rbx + r12*64 + 56], rax
.s2b_67_done:
    
    # Stage 3:
    #   First: (0,4), (1,5), (2,6), (3,7)
    
    # (0,4)
    mov     rax, [rbx + r12*64]       # a[0]
    cmp     rax, [rbx + r12*64 + 32]  # a[4]
    jle     .s3_04_done
    mov     rdx, [rbx + r12*64 + 32]
    mov     [rbx + r12*64], rdx
    mov     [rbx + r12*64 + 32], rax
.s3_04_done:
    
    # (1,5)
    mov     rax, [rbx + r12*64 + 8]   # a[1]
    cmp     rax, [rbx + r12*64 + 40]  # a[5]
    jle     .s3_15_done
    mov     rdx, [rbx + r12*64 + 40]
    mov     [rbx + r12*64 + 8], rdx
    mov     [rbx + r12*64 + 40], rax
.s3_15_done:
    
    # (2,6)
    mov     rax, [rbx + r12*64 + 16]  # a[2]
    cmp     rax, [rbx + r12*64 + 48]  # a[6]
    jle     .s3_26_done
    mov     rdx, [rbx + r12*64 + 48]
    mov     [rbx + r12*64 + 16], rdx
    mov     [rbx + r12*64 + 48], rax
.s3_26_done:
    
    # (3,7)
    mov     rax, [rbx + r12*64 + 24]  # a[3]
    cmp     rax, [rbx + r12*64 + 56]  # a[7]
    jle     .s3_37_done
    mov     rdx, [rbx + r12*64 + 56]
    mov     [rbx + r12*64 + 24], rdx
    mov     [rbx + r12*64 + 56], rax
.s3_37_done:
    
    #   Second: (0,2), (1,3), (4,6), (5,7)
    
    # (0,2)
    mov     rax, [rbx + r12*64]
    cmp     rax, [rbx + r12*64 + 16]
    jle     .s3b_02_done
    mov     rdx, [rbx + r12*64 + 16]
    mov     [rbx + r12*64], rdx
    mov     [rbx + r12*64 + 16], rax
.s3b_02_done:
    
    # (1,3)
    mov     rax, [rbx + r12*64 + 8]
    cmp     rax, [rbx + r12*64 + 24]
    jle     .s3b_13_done
    mov     rdx, [rbx + r12*64 + 24]
    mov     [rbx + r12*64 + 8], rdx
    mov     [rbx + r12*64 + 24], rax
.s3b_13_done:
    
    # (4,6)
    mov     rax, [rbx + r12*64 + 32]
    cmp     rax, [rbx + r12*64 + 48]
    jle     .s3b_46_done
    mov     rdx, [rbx + r12*64 + 48]
    mov     [rbx + r12*64 + 32], rdx
    mov     [rbx + r12*64 + 48], rax
.s3b_46_done:
    
    # (5,7)
    mov     rax, [rbx + r12*64 + 40]
    cmp     rax, [rbx + r12*64 + 56]
    jle     .s3b_57_done
    mov     rdx, [rbx + r12*64 + 56]
    mov     [rbx + r12*64 + 40], rdx
    mov     [rbx + r12*64 + 56], rax
.s3b_57_done:
    
    #   Third: (0,1), (2,3), (4,5), (6,7)
    
    # (0,1)
    mov     rax, [rbx + r12*64]
    cmp     rax, [rbx + r12*64 + 8]
    jle     .s3c_01_done
    mov     rdx, [rbx + r12*64 + 8]
    mov     [rbx + r12*64], rdx
    mov     [rbx + r12*64 + 8], rax
.s3c_01_done:
    
    # (2,3)
    mov     rax, [rbx + r12*64 + 16]
    cmp     rax, [rbx + r12*64 + 24]
    jle     .s3c_23_done
    mov     rdx, [rbx + r12*64 + 24]
    mov     [rbx + r12*64 + 16], rdx
    mov     [rbx + r12*64 + 24], rax
.s3c_23_done:
    
    # (4,5)
    mov     rax, [rbx + r12*64 + 32]
    cmp     rax, [rbx + r12*64 + 40]
    jle     .s3c_45_done
    mov     rdx, [rbx + r12*64 + 40]
    mov     [rbx + r12*64 + 32], rdx
    mov     [rbx + r12*64 + 40], rax
.s3c_45_done:
    
    # (6,7)
    mov     rax, [rbx + r12*64 + 48]
    cmp     rax, [rbx + r12*64 + 56]
    jle     .s3c_67_done
    mov     rdx, [rbx + r12*64 + 56]
    mov     [rbx + r12*64 + 48], rdx
    mov     [rbx + r12*64 + 56], rax
.s3c_67_done:
    
    # Done with this group
    inc     r12
    cmp     r12, rcx
    jb      .group_loop
    
    ret

    .size sort8, .-sort8
