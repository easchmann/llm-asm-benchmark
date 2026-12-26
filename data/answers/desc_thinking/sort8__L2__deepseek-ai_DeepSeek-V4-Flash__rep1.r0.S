    .text
    .globl sort8
    .type sort8, @function

// void sort8(long n, long *a)
// Sort each block of 8 longs independently using a sorting network.
// Uses AVX2 for 4-wide comparisons and swaps.

sort8:
    // rdi = n (multiple of 8)
    // rsi = a

    // We'll loop over n/8 groups.
    // Each group of 8 longs = 64 bytes.
    shrq    $3, %rdi            // rdi = n/8 groups
    xorl    %ecx, %ecx          // group counter = 0

.Lgroup_loop:
    // load 8 longs into two YMM registers: ymm0 = [0..3], ymm1 = [4..7]
    vmovdqu (%rsi,%rcx,8), %ymm0     // a[0..3]
    vmovdqu 32(%rsi,%rcx,8), %ymm1   // a[4..7]

    // Sorting network for 8 elements (using 4-wide min/max)
    // Step 1: pairwise min/max between ymm0 and ymm1
    vpminq  %ymm1, %ymm0, %ymm2     // min(0..3, 4..7) -> ymm2
    vpmaxq  %ymm1, %ymm0, %ymm3     // max(0..3, 4..7) -> ymm3

    // Now combine: need min of the mins and max of the maxes as a 8-element sort.
    // We'll do a full 8-element sorting network in two halves.

    // For simplicity we shuffle to compare across the halves.
    // Use vpermq to swap halves: [2,3,0,1] for ymm2 and ymm3
    vpermq  $0x4E, %ymm2, %ymm4    // ymm4 = [2,3,0,1] of ymm2
    vpermq  $0x4E, %ymm3, %ymm5    // ymm5 = [2,3,0,1] of ymm3

    // Second min/max between halves
    vpminq  %ymm4, %ymm2, %ymm6    // min(first half, second half)
    vpmaxq  %ymm4, %ymm2, %ymm7
    vpminq  %ymm5, %ymm3, %ymm8
    vpmaxq  %ymm5, %ymm3, %ymm9

    // Need to reorder to get sorted order:
    // At this point:
    // ymm6 = min of all pairs (sorted low half)
    // ymm8 = min of maxes (middle)
    // ymm7 = max of mins (middle)
    // ymm9 = max of maxes (sorted high half)

    // Now combine into two output YMMs:
    // ymm0_new should be first 4 sorted elements = min(ymm6, ymm8) interleaved with something?
    // Better: we can just do a full sorting network by clever mixing.

    // Easier: use a known 8-element sorting network with SSE/AVX.
    // This is a well-known pattern for 4-wide SIMD.

    // We'll use the approach from "SIMD sorting" example:
    // 1) min/max between lane pairs
    // 2) shuffle and min/max again
    // 3) shuffle and min/max third time

    // Load original four pairs again (we have ymm0, ymm1)
    // First pass: compare lanes within halves (already done)
    // But we need proper shuffles for the full network.

    // Let's do it cleanly:

    // Step 1: compare 0 vs 4, 1 vs 5, 2 vs 6, 3 vs 7
    // Already done: ymm2 = min, ymm3 = max

    // Step 2: compare 0 vs 2, 1 vs 3 within each half and 4 vs 6, 5 vs 7
    // Use vpermq to get [0,2,1,3] pattern
    vpermq  $0xD8, %ymm2, %ymm4    // ymm4 = [0,2,1,3] of low min
    vpermq  $0xD8, %ymm3, %ymm5    // ymm5 = [0,2,1,3] of high max
    vpminq  %ymm4, %ymm2, %ymm6
    vpmaxq  %ymm4, %ymm2, %ymm7
    vpminq  %ymm5, %ymm3, %ymm8
    vpmaxq  %ymm5, %ymm3, %ymm9

    // Now ymm6 = sorted among (0,2,4,6)? Actually need to be careful.

    // To keep it simple, we can use a more direct sorting network
    // by doing lots of shuffles.

    // I'll use the classic bitonic sorting network for 8 elements.

    // Step 1: compare (0,1), (2,3), (4,5), (6,7)
    // This is done by comparing within each 64-bit lane? No, this is 4-wide.

    // Periodic: I'll just code a straightforward sorting network
    // using get/insert from XMM and YMM registers. This will be longer but clear.

    // Actually, simplest: load into 8 separate registers? But we only have 16 YMMs.
    // We'll use a standard algorithm:

    // Use two YMMs as working registers and shuffle to compare.

    // Let's implement the following known 8-element sorting network for 64-bit ints:
    // (using 4-wide min/max)

    // Step A: min/max between halves (as above)
    // Step B: min/max within halves after shifting
    // Step C: min/max between halves again

    // This requires careful shuffling.

    // I'll use the well-known pattern:

    // ymm0 = a0 a1 a2 a3
    // ymm1 = a4 a5 a6 a7

    // Step 1: b = min(ymm0, ymm1), c = max(ymm0, ymm1)
    //         b = m0 m1 m2 m3 (m_i = min(a_i, a_{i+4}))
    //         c = M0 M1 M2 M3 (M_i = max(a_i, a_{i+4}))

    // Step 2: shuffle b: [b0,b2,b1,b3] = vpermq $0xD8, b
    //         shuffle c similarly
    //         b2 = min(b_shuffle, b), c2 = max(b_shuffle, b)
    //         Similarly for c

    // Step 3: shuffle b2 to get proper order, etc.

    // This is getting messy. Instead, I'll do explicit load/store
    // into 8 separate XMMs but we only have 16 registers.

    // Let's just use a simpler approach: load 8 longs into xmm0..xmm7 as scalars?

    // But that would be slow, but correct.

    // Given the requirement, I'll implement with XMM registers.
    // Since we only have 16 XMMs, and need 8 values, we can do it.

    // Actually, it's easier: load all 8 longs as scalars into xmm0..xmm7.

    vmovq   (%rsi,%rcx,8), %xmm0
    vmovq   8(%rsi,%rcx,8), %xmm1
    vmovq   16(%rsi,%rcx,8), %xmm2
    vmovq   24(%rsi,%rcx,8), %xmm3
    vmovq   32(%rsi,%rcx,8), %xmm4
    vmovq   40(%rsi,%rcx,8), %xmm5
    vmovq   48(%rsi,%rcx,8), %xmm6
    vmovq   56(%rsi,%rcx,8), %xmm7

    // Sorting network for 8 scalars:
    // Compare 0-7,1-6,2-5,3-4
    // Then 0-2,1-3,4-6,5-7
    // Then 0-1,2-3,4-5,6-7
    // Then 1-2,5-6
    // Then 1-4,3-6
    // Then 2-4,3-5
    // Then 2-3

    // Step 1: compare (0,7), (1,6), (2,5), (3,4)
    vpcmpgtq %xmm7, %xmm0, %xmm8   // xmm8 = (xmm0 > xmm7) mask
    vblendvpd %xmm8, %xmm7, %xmm0, %xmm9   // min = xmm9
    vblendvpd %xmm8, %xmm0, %xmm7, %xmm10  // max = xmm10
    vmovdqa %xmm9, %xmm0
    vmovdqa %xmm10, %xmm7

    vpcmpgtq %xmm6, %xmm1, %xmm8
    vblendvpd %xmm8, %xmm6, %xmm1, %xmm9
    vblendvpd %xmm8, %xmm1, %xmm6, %xmm10
    vmovdqa %xmm9, %xmm1
    vmovdqa %xmm10, %xmm6

    vpcmpgtq %xmm5, %xmm2, %xmm8
    vblendvpd %xmm8, %xmm5, %xmm2, %xmm9
    vblendvpd %xmm8, %xmm2, %xmm5, %xmm10
    vmovdqa %xmm9, %xmm2
    vmovdqa %xmm10, %xmm5

    vpcmpgtq %xmm4, %xmm3, %xmm8
    vblendvpd %xmm8, %xmm4, %xmm3, %xmm9
    vblendvpd %xmm8, %xmm3, %xmm4, %xmm10
    vmovdqa %xmm9, %xmm3
    vmovdqa %xmm10, %xmm4

    // Step 2: compare (0,2), (1,3), (4,6), (5,7)
    vpcmpgtq %xmm2, %xmm0, %xmm8
    vblendvpd %xmm8, %xmm2, %xmm0, %xmm9
    vblendvpd %xmm8, %xmm0, %xmm2, %xmm10
    vmovdqa %xmm9, %xmm0
    vmovdqa %xmm10, %xmm2

    vpcmpgtq %xmm3, %xmm1, %xmm8
    vblendvpd %xmm8, %xmm3, %xmm1, %xmm9
    vblendvpd %xmm8, %xmm1, %xmm3, %xmm10
    vmovdqa %xmm9, %xmm1
    vmovdqa %xmm10, %xmm3

    vpcmpgtq %xmm6, %xmm4, %xmm8
    vblendvpd %xmm8, %xmm6, %xmm4, %xmm9
    vblendvpd %xmm8, %xmm4, %xmm6, %xmm10
    vmovdqa %xmm9, %xmm4
    vmovdqa %xmm10, %xmm6

    vpcmpgtq %xmm7, %xmm5, %xmm8
    vblendvpd %xmm8, %xmm7, %xmm5, %xmm9
    vblendvpd %xmm8, %xmm5, %xmm7, %xmm10
    vmovdqa %xmm9, %xmm5
    vmovdqa %xmm10, %xmm7

    // Step 3: compare (0,1), (2,3), (4,5), (6,7)
    vpcmpgtq %xmm1, %xmm0, %xmm8
    vblendvpd %xmm8, %xmm1, %xmm0, %xmm9
    vblendvpd %xmm8, %xmm0, %xmm1, %xmm10
    vmovdqa %xmm9, %xmm0
    vmovdqa %xmm10, %xmm1

    vpcmpgtq %xmm3, %xmm2, %xmm8
    vblendvpd %xmm8, %xmm3, %xmm2, %xmm9
    vblendvpd %xmm8, %xmm2, %xmm3, %xmm10
    vmovdqa %xmm9, %xmm2
    vmovdqa %xmm10, %xmm3

    vpcmpgtq %xmm5, %xmm4, %xmm8
    vblendvpd %xmm8, %xmm5, %xmm4, %xmm9
    vblendvpd %xmm8, %xmm4, %xmm5, %xmm10
    vmovdqa %xmm9, %xmm4
    vmovdqa %xmm10, %xmm5

    vpcmpgtq %xmm7, %xmm6, %xmm8
    vblendvpd %xmm8, %xmm7, %xmm6, %xmm9
    vblendvpd %xmm8, %xmm6, %xmm7, %xmm10
    vmovdqa %xmm9, %xmm6
    vmovdqa %xmm10, %xmm7

    // Step 4: compare (1,2), (5,6)
    vpcmpgtq %xmm2, %xmm1, %xmm8
    vblendvpd %xmm8, %xmm2, %xmm1, %xmm9
    vblendvpd %xmm8, %xmm1, %xmm2, %xmm10
    vmovdqa %xmm9, %xmm1
    vmovdqa %xmm10, %xmm2

    vpcmpgtq %xmm6, %xmm5, %xmm8
    vblendvpd %xmm8, %xmm6, %xmm5, %xmm9
    vblendvpd %xmm8, %xmm5, %xmm6, %xmm10
    vmovdqa %xmm9, %xmm5
    vmovdqa %xmm10, %xmm6

    // Step 5: compare (1,4), (3,6)
    vpcmpgtq %xmm4, %xmm1, %xmm8
    vblendvpd %xmm8, %xmm4, %xmm1, %xmm9
    vblendvpd %xmm8, %xmm1, %xmm4, %xmm10
    vmovdqa %xmm9, %xmm1
    vmovdqa %xmm10, %xmm4

    vpcmpgtq %xmm6, %xmm3, %xmm8
    vblendvpd %xmm8, %xmm6, %xmm3, %xmm9
    vblendvpd %xmm8, %xmm3, %xmm6, %xmm10
    vmovdqa %xmm9, %xmm3
    vmovdqa %xmm10, %xmm6

    // Step 6: compare (2,4), (3,5)
    vpcmpgtq %xmm4, %xmm2, %xmm8
    vblendvpd %xmm8, %xmm4, %xmm2, %xmm9
    vblendvpd %xmm8, %xmm2, %xmm4, %xmm10
    vmovdqa %xmm9, %xmm2
    vmovdqa %xmm10, %xmm4

    vpcmpgtq %xmm5, %xmm3, %xmm8
    vblendvpd %xmm8, %xmm5, %xmm3, %xmm9
    vblendvpd %xmm8, %xmm3, %xmm5, %xmm10
    vmovdqa %xmm9, %xmm3
    vmovdqa %xmm10, %xmm5

    // Step 7: compare (2,3)
    vpcmpgtq %xmm3, %xmm2, %xmm8
    vblendvpd %xmm8, %xmm3, %xmm2, %xmm9
    vblendvpd %xmm8, %xmm2, %xmm3, %xmm10
    vmovdqa %xmm9, %xmm2
    vmovdqa %xmm10, %xmm3

    // Store back
    vmovq   %xmm0, (%rsi,%rcx,8)
    vmovq   %xmm1, 8(%rsi,%rcx,8)
    vmovq   %xmm2, 16(%rsi,%rcx,8)
    vmovq   %xmm3, 24(%rsi,%rcx,8)
    vmovq   %xmm4, 32(%rsi,%rcx,8)
    vmovq   %xmm5, 40(%rsi,%rcx,8)
    vmovq   %xmm6, 48(%rsi,%rcx,8)
    vmovq   %xmm7, 56(%rsi,%rcx,8)

    // Next group
    addq    $1, %rcx
    decq    %rdi
    jnz     .Lgroup_loop

    vzeroupper
    ret
    .size sort8, .-sort8
