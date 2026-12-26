    .text
    .globl sort8
    .type sort8, @function

sort8:
    # System V calling convention:
    #   rdi = n (long)
    #   rsi = a (long*)
    #   n is a positive multiple of 8
    #   We need to sort each group of 8 consecutive long elements

    # Number of groups = n / 8
    # Each group is 8 * 8 = 64 bytes

    # We'll process each group of 8 elements
    # For each group, we need to sort 64-bit integers

    movq    %rsi, %r8        # r8 = pointer to start of array
    movq    %rdi, %r9        # r9 = n
    shrq    $3, %r9          # r9 = n/8 = number of groups

    # Loop over groups
    # For each group, we load 8 64-bit integers and sort them

sort8_loop:
    # Current group starts at r8
    # Load 8 64-bit integers into registers
    # Using SIMD: we can load 64 bytes at once
    
    # Load 64 bytes (8 longs) into a YMM register
    vmovdqa %ymm0(%r8), %ymm0
    
    # Now we need to sort 8 64-bit integers in ymm0
    # 
    # Strategy: We'll use a sorting network for 8 64-bit integers.
    # The sorting network for 8 elements requires 19 comparisons.
    # Each comparison-swap on two 64-bit values within a YMM register
    # can be done with vminps/vmaxps (for unsigned) or with signed variants.
    # 
    # Actually, for signed integers, we need to be careful. Let's think about this differently.
    #
    # Alternative approach: Use a bitonic sort or insertion sort with SIMD shuffles.
    # 
    # Let me use a simpler approach: extract all 8 elements into scalar registers,
    # sort them with a standard sorting network, then store them back.
    
    # Actually, let's use SIMD more effectively. We can sort 8 64-bit integers
    # using a series of compare/permute operations.
    #
    # Here's a plan using a well-known sorting network for 8 elements:
    # Elements indexed 0-7.
    # 
    # Bitonic sort for 8 elements (ascending):
    # Step 1: Sort pairs (0,1), (2,3), (4,5), (6,7) - ascending
    # Step 2: Sort quads (0,1,2,3), (4,5,6,7) - ascending
    # Step 3: Merge two sorted quads into one sorted octet
    #
    # Actually, let me just use a simple approach with scalar extraction and a
    # sorting network in scalar registers.
    
    # Extract the 8 64-bit values
    # ymm0 contains [elem0, elem1, elem2, elem3, elem4, elem5, elem6, elem7]
    # where elem0 is the first (lowest address)
    
    # We'll extract to scalar registers
    # Using vextracti128 and vpextrq
    
    # Lower 128 bits: elements 0-3
    # Upper 128 bits: elements 4-7
    
    # Let's use a different approach: do the sort using SIMD compare and min/max
    # For signed integers, we can use vminsd/vmaxsd but those work on doubles.
    # 
    # For integer comparison, SSE2/AVX2 provides pcmpeqq, etc., but for less-than
    # we need to use pcmpgtq which does signed greater-than comparison.
    #
    # So we can do:
    #   For two 64-bit values a and b:
    #     cmp_mask = pcmpgtq(a, b)  # all bits 1 where a > b
    #     min = pmin... hmm, there's no pminq in SSE2/AVX2 for signed integers!
    #
    # Wait, AVX2 has pminsq and pmaxsq for signed quadwords! Let me check.
    # Yes, AVX2 introduced vpminsq and vpmaxsq for 64-bit signed integers.
    #
    # So we can use:
    #   vpminsq - signed minimum
    #   vpmaxsq - signed maximum
    #
    # But we need to swap elements, not just compute min/max of corresponding lanes.
    # The challenge is that vpminsq/vpmaxsq operate lane-by-lane.
    #
    # Let me think about this differently. I'll use a bitonic sort network
    # implemented with shuffles and min/max.
    
    # Actually, the cleanest approach for 8 elements might be to just use
    # scalar registers and a sorting network. Let's do that.
    
    # Extract all 8 values
    # From ymm0:
    #   Lower xmm: elements 0,1,2,3 (0 is LSB of first qword)
    #   Upper xmm: elements 4,5,6,7
    
    # Let me use vpermq to get individual elements, or just extract.
    
    # Simpler: use vextracti64x2 to get 128-bit halves, then vpextrq
    
    # Lower 128 bits -> xmm8
    vextracti128 $0, %ymm0, %xmm8
    # Upper 128 bits -> xmm9  
    vextracti128 $1, %ymm0, %xmm9
    
    # Now extract individual 64-bit values
    # From xmm8 (elements 0-3):
    vpextrq $0, %xmm8, %rax   # a[0]
    vpextrq $1, %xmm8, %rbx   # a[1]
    vpextrq $2, %xmm8, %rcx   # a[2]
    vpextrq $3, %xmm8, %rdx   # a[3]
    
    # From xmm9 (elements 4-7):
    vpextrq $0, %xmm9, %r10   # a[4]
    vpextrq $1, %xmm9, %r11   # a[5]
    vpextrq $2, %xmm9, %r12   # a[6]
    vpextrq $3, %xmm9, %r13   # a[7]
    
    # Now sort these 8 values using a sorting network
    # Registers: rax, rbx, rcx, rdx, r10, r11, r12, r13
    # Index:      0,    1,    2,    3,    4,    5,    6,    7
    
    # Sorting network for 8 elements (19 comparators):
    # Layer 1 (compare-swap pairs, all ascending):
    #   (0,1), (2,3), (4,5), (6,7)
    # Layer 2 (compare-swap for quads):
    #   (0,2), (1,3), (4,6), (5,7)
    # Layer 3:
    #   (0,4), (1,5), (2,6), (3,7)
    # Layer 4:
    #   (1,5), (2,6)
    # Layer 5:
    #   (1,3), (2,4), (5,7)
    # Layer 6:
    #   (2,3), (4,5)
    # Layer 7:
    #   (2,4)
    
    # Wait, let me use a known correct sorting network for 8 elements.
    # Here's one with 19 comparators:
    
    # Comparators (i,j) mean: if reg[i] > reg[j], swap them.
    
    # Let me define a macro-like approach in assembly.
    
    # (0,1)
    cmpq    %rbx, %rax
    jle     1f
    xchgq   %rax, %rbx
1:
    # (2,3)
    cmpq    %rdx, %rcx
    jle     2f
    xchgq   %rcx, %rdx
2:
    # (4,5)
    cmpq    %r11, %r10
    jle     3f
    xchgq   %r10, %r11
3:
    # (6,7)
    cmpq    %r13, %r12
    jle     4f
    xchgq   %r12, %r13
4:
    # (0,2)
    cmpq    %rcx, %rax
    jle     5f
    xchgq   %rax, %rcx
5:
    # (1,3)
    cmpq    %rdx, %rbx
    jle     6f
    xchgq   %rbx, %rdx
6:
    # (4,6)
    cmpq    %r12, %r10
    jle     7f
    xchgq   %r10, %r12
7:
    # (5,7)
    cmpq    %r13, %r11
    jle     8f
    xchgq   %r11, %r13
8:
    # (0,4)
    cmpq    %r10, %rax
    jle     9f
    xchgq   %rax, %r10
9:
    # (1,5)
    cmpq    %r11, %rbx
    jle     10f
    xchgq   %rbx, %r11
10:
    # (2,6)
    cmpq    %r12, %rcx
    jle     11f
    xchgq   %rcx, %r12
11:
    # (3,7)
    cmpq    %r13, %rdx
    jle     12f
    xchgq   %rdx, %r13
12:
    # (1,5)
    cmpq    %r11, %rbx
    jle     13f
    xchgq   %rbx, %r11
13:
    # (2,6)
    cmpq    %r12, %rcx
    jle     14f
    xchgq   %rcx, %r12
14:
    # (1,3)
    cmpq    %rdx, %rbx
    jle     15f
    xchgq   %rbx, %rdx
15:
    # (2,4)
    cmpq    %r10, %rcx
    jle     16f
    xchgq   %rcx, %r10
16:
    # (5,7)
    cmpq    %r13, %r11
    jle     17f
    xchgq   %r11, %r13
17:
    # (2,3)
    cmpq    %rdx, %rcx
    jle     18f
    xchgq   %rcx, %rdx
18:
    # (4,5)
    cmpq    %r11, %r10
    jle     19f
    xchgq   %r10, %r11
19:
    # (2,4)
    cmpq    %r10, %rcx
    jle     20f
    xchgq   %rcx, %r10
20:
    
    # Now rax, rbx, rcx, rdx, r10, r11, r12, r13 are sorted in ascending order
    
    # Pack them back into a YMM register and store
    # rax = sorted[0], rbx = sorted[1], rcx = sorted[2], rdx = sorted[3]
    # r10 = sorted[4], r11 = sorted[5], r12 = sorted[6], r13 = sorted[7]
    
    # Build xmm8 from sorted[0..3]
    vpinsrq   $0, %rax, %xmm8, %xmm8
    vpinsrq   $1, %rbx, %xmm8, %xmm8
    vpinsrq   $2, %rcx, %xmm8, %xmm8
    vpinsrq   $3, %rdx, %xmm8, %xmm8
    
    # Build xmm9 from sorted[4..7]
    vpinsrq   $0, %r10, %xmm9, %xmm9
    vpinsrq   $1, %r11, %xmm9, %xmm9
    vpinsrq   $2, %r12, %xmm9, %xmm9
    vpinsrq   $3, %r13, %xmm9, %xmm9
    
    # Combine into ymm0
    # ymm0 = [xmm8 (lower), xmm9 (upper)]
    vinserti128 $1, %xmm9, %ymm8, %ymm0
    
    # Store back to memory
    vmovdqa %ymm0, %r8
    
    # Advance to next group
    addq    $64, %r8
    decq    %r9
    jne     sort8_loop
    
    ret
    
    .size sort8, .-sort8
