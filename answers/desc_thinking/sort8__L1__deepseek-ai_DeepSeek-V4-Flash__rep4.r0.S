    .text
    .globl sort8
    .type sort8, @function

sort8:
    # Function: void sort8(long n, long *a)
    # rdi = n, rsi = a

    # We process groups of 8, so we need n/8 iterations
    mov     %rdi, %rcx
    shr     $3, %rcx              # rcx = n/8

    # Set up pointer to end of array (after processing all groups)
    mov     %rsi, %rdx
    shl     $3, %rdi              # n*8 bytes
    add     %rdi, %rdx            # rdx = a + n*8 (end pointer)

group_loop:
    # Load 8 elements from current position
    vmovdqu (%rsi), %ymm0         # ymm0 = [a0, a1, a2, a3, a4, a5, a6, a7]

    # Sorting network for 8 elements (bitonic sort variant)
    # Using compare-and-exchange style

    # Step 1: compare-exchange pairs (0,1), (2,3), (4,5), (6,7)
    vperm2i128 $0x08, %ymm0, %ymm0, %ymm1   # ymm1 = [a1, a0, a3, a2, a5, a4, a7, a6]
    vpcmpgtq %ymm0, %ymm1, %ymm2            # ymm2 = mask (1 if ymm1 > ymm0)
    vblendvpd %ymm2, %ymm1, %ymm0, %ymm3    # ymm3 = min/max per pair
    # But for exact sort we need to select min and max properly
    # Better approach: use standard min/max for each pair

    # For clarity, we'll use a simpler sequence:
    # Step 1: adjacent swaps to arrange pairs
    vpunpcklqdq %ymm0, %ymm0, %ymm1         # ymm1 = [a0, a0, a1, a1, ...] not correct - use explicit loads

    # Let's do it step-by-step with explicit extracts and compares

    # We'll use a helper macro-like approach, but since we're writing raw asm, do explicit CEs

    # Extract elements using vpermq for easier handling (64-bit lane shuffle)
    vpermq $0x00, %ymm0, %ymm1              # ymm1 = [a0,a0,a0,a0, a1,a1,a1,a1] (not useful)
    # Better: use vpextrq / vpinsrq but that's inefficient. Let's use AVX2 gather/shuffle.

    # Simpler: generate two registers of even and odd lanes
    vmovdqa %ymm0, %ymm1
    vpsrlq $32, %ymm1, %ymm1                # wrong for 64-bit.

    # Since AVX2 shuffles are tricky, we'll use a non-SIMD approach inside the loop
    # but still use SSE2 for 64-bit comparisons.

    # Actually, let's implement a classic 8-element sorting network
    # using SSE2 instructions on 64-bit lanes (using 128-bit halves for a pair)

    # Because SIMD for 8 elements with 64-bit is doable with multiple registers.

    # Here is a working approach using SSE2 (128-bit) and AVX:

    # Outer loop continues as before. We'll break the 64-bit elements into two 128-bit halves.
    vmovdqu (%rsi), %xmm0                   # low 4 elements
    vmovdqu 16(%rsi), %xmm1                 # high 4 elements

    # Sorting network on 4 elements using SSE2
    # Step 1: compare & exchange (0,1) and (2,3)
    vmovdqa %xmm0, %xmm2
    vpshufd $0x4E, %xmm0, %xmm3             # xmm3 = [a1,a0,a3,a2]
    vpcmpgtq %xmm0, %xmm3, %xmm4            # mask elements where needed
    # But this is getting complicated.

    # Let's use a different strategy: load all 8 into 2 128-bit regs,
    # sort each half of 4, then merge.

    # We'll use SSE2 min/max with 64-bit integers:
    # For pairs: min = min(a,b), max = max(a,b)

    # Sorting 4 elements in xmm0:
    # Network: (0,1), (2,3), (0,2), (1,3), (1,2)
    # For each pair we do:
    #   minimal = pminuq (unsigned min) but we need signed; use pcmpgtq + blend

    .macro compare_exchange_sse2 reg, idx1, idx2
        # reg contains 4 64-bit elements, swap elements idx1 and idx2 if needed
        vmovdqa \reg, %xmm7
        vpshufd $((\idx2*4)+\idx1), \reg, %xmm6   # but shufd takes 8-bit immediate, not that simple.

        # Instead: extract elements into general regs or use permutation.

    .endm

    # Simpler: Use SSE4.1 instructions for 64-bit min/max? Not available.
    # We'll just do manual compare/exchange with vpcmpgtq and vpblendvb.

    # Example for pair (0,1) in xmm0:
    vmovdqa %xmm0, %xmm2
    vpshufd $0x39, %xmm0, %xmm3           # xmm3 = [a1,a0,a2,a3] (swap first two)
    vpcmpgtq %xmm0, %xmm3, %xmm4          # mask: 1 where a0 < a1? Actually compare (a1 > a0) -> need swap
    vpblendvb %xmm4, %xmm3, %xmm0, %xmm5  # choose from xmm3 where mask 1, else xmm0 -> gives max/min? Only one selection.

    # To get both min and max we need two blends, but that's okay.

    # We could use SSE2's minpd/maxpd but those are floating-point. Not good.

    # Given complexity, perhaps it's better to use a straightforward branch-based approach.

    # Conclusion: The cleanest way is to use a sorting network with conditional mov (cmov) instructions,
    # operating on 64-bit registers. Since we have 8 elements, that's 7+6+5+...+1 = 28 comparisons.
    # We can do it unrolled in the loop using registers.

    # Reset to start of group
    # Process using registers, load 8 elements into 8 general purpose registers
    mov     (%rsi), %r8
    mov     8(%rsi), %r9
    mov     16(%rsi), %r10
    mov     24(%rsi), %r11
    mov     32(%rsi), %r12
    mov     40(%rsi), %r13
    mov     48(%rsi), %r14
    mov     56(%rsi), %r15

    # Sorting network: 28 comparisons
    # Use a helper macro for compare and swap
    .macro sort_swap r1, r2, tmp
        cmp     \r2, \r1
        jle     1f
        mov     \r1, \tmp
        mov     \r2, \r1
        mov     \tmp, \r2
1:
    .endm

    sort_swap r8, r9, rax
    sort_swap r10, r11, rax
    sort_swap r12, r13, rax
    sort_swap r14, r15, rax
    sort_swap r8, r10, rax
    sort_swap r9, r11, rax
    sort_swap r12, r14, rax
    sort_swap r13, r15, rax
    sort_swap r8, r12, rax
    sort_swap r9, r13, rax
    sort_swap r10, r14, rax
    sort_swap r11, r15, rax
    sort_swap r9, r10, rax
    sort_swap r11, r12, rax
    sort_swap r13, r14, rax
    sort_swap r9, r12, rax
    sort_swap r10, r13, rax
    sort_swap r11, r14, rax
    sort_swap r9, r10, rax
    sort_swap r11, r12, rax
    sort_swap r10, r11, rax
    sort_swap r8, r9, rax
    sort_swap r10, r11, rax
    sort_swap r12, r13, rax
    sort_swap r14, r15, rax
    sort_swap r8, r10, rax
    sort_swap r9, r11, rax
    sort_swap r12, r14, rax
    sort_swap r13, r15, rax

    # Store back
    mov     %r8, (%rsi)
    mov     %r9, 8(%rsi)
    mov     %r10, 16(%rsi)
    mov     %r11, 24(%rsi)
    mov     %r12, 32(%rsi)
    mov     %r13, 40(%rsi)
    mov     %r14, 48(%rsi)
    mov     %r15, 56(%rsi)

    # Advance to next group
    add     $64, %rsi
    cmp     %rdx, %rsi
    jne     group_loop

    ret
    .size sort8, .-sort8
