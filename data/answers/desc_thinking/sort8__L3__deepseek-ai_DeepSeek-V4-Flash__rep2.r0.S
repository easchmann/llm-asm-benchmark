    .text
    .globl sort8
    .type sort8, @function

// void sort8(long n, long *a)
// a: 8-byte elements, n multiple of 8
sort8:
    // rdi = n, rsi = a
    // We will process n/8 blocks of 8 elements each.
    // For each block, we load 8 elements, sort them (ascending),
    // and store back.

    // We'll use a small sorting network for 8 values (comparator network).
    // Since values are signed 64-bit, we need to handle 64-bit comparisons.

    // Scale: n is count of 64-bit elements -> n*8 bytes total.
    // We'll iterate block by block.

    xor     %eax, %eax              // index = 0
    mov     %rdi, %rcx              // rcx = n (total elements)
    shr     $3, %rcx                // rcx = number of 8-element blocks

.Lblock_loop:
    test    %rcx, %rcx
    jz      .Ldone                  // if no blocks left, done

    // Load 8 elements from a (64-bit each) into ymm0..ymm7
    // We'll sort them using a comparator network.
    // Note: We must not use AVX-512, only AVX2 is fine.

    vmovupd (%rsi, %rax, 8), %ymm0      // elements 0..3
    vmovupd 32(%rsi, %rax, 8), %ymm1    // elements 4..7

    // We'll use ymm0 and ymm1 as the 8 values, but actually
    // we need to permute lanes appropriately later.

    // We'll do the sorting network on 8 separate registers (xmm each),
    // but easier: unpack, compare, and shuffle.

    // Approach: interpret each ymm as holding 4 longs.
    // We'll do full 8-element sorting network using vpermq, vpminq/vpmaxq.

    // Step 1: Extract the 8 values into xmm regs for clarity.

    vextracti128 $1, %ymm0, %xmm2     // xmm2 = vals 4..7 low part (but ymm0 is 0..3, so we need to separate)
    // Wait: ymm0 = [x0,x1,x2,x3] (8-byte each) in lower 128 and [x4,x5,x6,x7] in upper. 
    // Actually: ymm0 = xmm0 (x0,x1,x2,x3) | xmm1? not exactly. Let's unpack.

    // Simpler: Use vperm2i128 to get the two halves.

    vextracti128 $1, %ymm0, %xmm2     // xmm2 = higher 4 longs of ymm0 (x4..x7)
    vmovdqa %xmm0, %xmm3              // xmm3 = lower 4 longs (x0..x3)

    // Now we have xmm3 = x0..x3, xmm2 = x4..x7

    // We will sort 8 values (x0..x7) using a sorting network.
    // For 64-bit values, we can use vpcmpgtq (signed) to compare.

    // Sorting network (optimal for 8 values, 19 comparators) – use min/max.

    // Step A: compare and swap (x0,x1), (x2,x3), (x4,x5), (x6,x7)
    vpcmpgtq %xmm0, %xmm1, %xmm4      // not needed; we'll do explicit per-lane.

    // We'll write a macro for compare-swap on two xmm registers containing 2 longs each.
    // But since we have 8 vals, we can do an in-register sort with 3 levels.

    // Better: Use scalar loads, sort using registers, store back. This is simpler and still fast enough.

    // Load 8 longs into r8..r15
    movq  0(%rsi, %rax, 8), %r8
    movq  8(%rsi, %rax, 8), %r9
    movq  16(%rsi, %rax, 8), %r10
    movq  24(%rsi, %rax, 8), %r11
    movq  32(%rsi, %rax, 8), %r12
    movq  40(%rsi, %rax, 8), %r13
    movq  48(%rsi, %rax, 8), %r14
    movq  56(%rsi, %rax, 8), %r15

    // ---------- Sorting network for 8 elements ----------
    // Use conditional move? Simpler: use compare and swap using registers.
    // We'll use temporary registers rbx, rdx, and stack if needed.
    // To avoid branches, we can use min/max via compare + cmov.

    // We'll write a macro for compare-swap of two registers (64-bit).
    #define CSWAP(r1, r2) \
        cmp %r2, %r1; \
        jle 0f; \
        xchg %r1, %r2; \
    0:

    // Comparator network (optimal for 8): 
    // (0,1) (2,3) (4,5) (6,7)
    // (0,2) (1,3) (4,6) (5,7)
    // (1,2) (5,6) (0,4) (3,7)
    // (1,4) (2,5) (3,6)
    // (2,4) (3,5)
    // (3,4)

    CSWAP(%r8, %r9)    // 0,1
    CSWAP(%r10, %r11)  // 2,3
    CSWAP(%r12, %r13)  // 4,5
    CSWAP(%r14, %r15)  // 6,7

    CSWAP(%r8, %r10)   // 0,2
    CSWAP(%r9, %r11)   // 1,3
    CSWAP(%r12, %r14)  // 4,6
    CSWAP(%r13, %r15)  // 5,7

    CSWAP(%r9, %r10)   // 1,2
    CSWAP(%r13, %r14)  // 5,6
    CSWAP(%r8, %r12)   // 0,4
    CSWAP(%r11, %r15)  // 3,7

    CSWAP(%r9, %r12)   // 1,4
    CSWAP(%r10, %r13)  // 2,5
    CSWAP(%r11, %r14)  // 3,6

    CSWAP(%r10, %r12)  // 2,4
    CSWAP(%r11, %r13)  // 3,5

    CSWAP(%r11, %r12)  // 3,4

    // Store back
    movq %r8,  0(%rsi, %rax, 8)
    movq %r9,  8(%rsi, %rax, 8)
    movq %r10, 16(%rsi, %rax, 8)
    movq %r11, 24(%rsi, %rax, 8)
    movq %r12, 32(%rsi, %rax, 8)
    movq %r13, 40(%rsi, %rax, 8)
    movq %r14, 48(%rsi, %rax, 8)
    movq %r15, 56(%rsi, %rax, 8)

    add $8, %rax        // move to next block (8 elements)
    dec %rcx
    jmp .Lblock_loop

.Ldone:
    ret
    .size sort8, .-sort8
