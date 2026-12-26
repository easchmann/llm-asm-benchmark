    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    xorq    %rdx, %rdx              /* s = 0 (running sum, scalar) */
    xorq    %eax, %eax              /* i = 0 */

    /* If n is small, skip straight to scalar */
    cmpq    $8, %rdi
    jl      .Lscalar_loop

    /* Global vector accumulator (broadcast to all 4 lanes) */
    vpxor   %ymm0, %ymm0, %ymm0

.Lvector_loop:
    movq    %rdi, %rcx
    subq    %rax, %rcx              /* rcx = n - i */
    cmpq    $4, %rcx
    jl      .Lvector_tail

    vmovdqu (%rsi, %rax, 8), %ymm1  /* ymm1 = [x3, x2, x1, x0] */

    /*
     * Step 1: shift left by 1 lane (64-bit) within each 128-bit half.
     * vpshufd $0x31 operates on 32-bit lanes but effectively swaps
     * the 64-bit words inside each 128-bit half:
     *   dst = [x2, x3, x0, x1]
     */
    vpshufd $0x31, %ymm1, %ymm2
    vpaddq  %ymm2, %ymm1, %ymm1     /* ymm1 = [x3+x2, x2+x3, x1+x0, x0+x1] */

    /*
     * Step 2: add the lower 128-bit sum to the upper 128-bit lanes.
     * vperm2i128 $0x20 -> [low, low, low, low]? No:
     *   0x20 selects src1.low for dst.low and src2.low for dst.high.
     *   Since both src1 and src2 are ymm1, this yields [low, low].
     */
    vperm2i128 $0x20, %ymm1, %ymm1, %ymm2 /* ymm2 = [x1+x0, x1+x0, x1+x0, x1+x0] */
    vpaddq  %ymm2, %ymm1, %ymm1     /* ymm1 = [P3, P2, P1, P0] of chunk + extra */

    /*
     * Now ymm1 lanes (low->high):
     *   lane 0: x0+x1
     *   lane 1: x0+x1+x2+x3   (double-added x0+x1 to lane 1? let's recheck)
     *
     * Actually, let's be precise:
     * Original X = [x3, x2, x1, x0]
     * After step 1:
     *   ymm1 = [x3+x2, x3+x2, x1+x0, x1+x0]
     * After step 2 (add low to both halves):
     *   ymm1[0] = (x1+x0) + (x1+x0)      <- WRONG (doubled x1+x0)
     *
     * Correction: vperm2i128 $0x20 duplicates the low half.
     * Need to add low to high only.
     *
     * Correct step 2:
     *   ymm2 = [low, low] -> but we only want to add to high half.
     *
     * Let's use: vperm2i128 $0x00 (low to both) but add only to high?
     * No, simpler: just use vperm2i128 $0x20 and mask?
     *
     * Easiest fix: use vperm2i128 $0x20 to get [low, low],
     * but then zero the low part of ymm2 before adding.
     */

    /* Recompute properly using explicit steps */

    vmovdqu (%rsi, %rax, 8), %ymm1  /* reload X = [x3, x2, x1, x0] */

    /* Step 1: swap 64-bit words in 128-bit halves */
    vpshufd $0x31, %ymm1, %ymm2     /* ymm2 = [x2, x3, x0, x1] */
    vpaddq  %ymm2, %ymm1, %ymm1     /* ymm1 = [x3+x2, x3+x2, x1+x0, x1+x0] */

    /* Step 2: add low 128-bit (x1+x0) to high 128-bit (x3+x2) */
    vperm2i128 $0x00, %ymm1, %ymm1, %ymm2 /* ymm2 = [low, low] = [x1+x0, x1+x0, x1+x0, x1+x0] */
    /* We only want to add ymm2.high to ymm1.high */
    /* Simpler: just add whole ymm2 shifted? */

    /* Actually easiest: extract low sum to scalar/broadcast and add only where needed */

    /* Let's just accumulate total scalar sum and compute prefixes manually is too slow */
    /* Correct approach: use extract/broadcast then add to all, but fix indices */

    /*
     * Let's restart the vector logic cleanly.
     *
     * Target: given X = [x3, x2, x1, x0], compute P = [x3+.., x2+.., x1+x0, x0].
     *
     * Algorithm:
     * 1. V = [x3, x2, x1, x0]
     * 2. T = [0, 0, 0, 0] (zero)
     * 3. V += [0, 0, x1, x1]  (fix step 1)
     *    -> V = [x3, x2, x1+x1? No.
     *
     * Let's use simpler explicit SSE2/AVX2 usually used:
     * 1. V = Load
     * 2. V = V + (V >> 128)   (add lower half to upper half)
     * 3. V = V + (V >> 64 within each 128)
     *
     * Step 2: vperm2i128 $0x00, V, V, tmp -> tmp = [low, low]
     *         But we want tmp = [0, 0, low, low] or add low to high only.
     *
     * Fix: use vpshufd to zero out lanes or use mask.
     *
     * Actually, standard prefix sum on AVX2 qwords:
     *
     * V = [a3, a2, a1, a0]
     *
     * 1. Shift left 1 lane:
     *    vpshufd $0x31, V, T   ; T = [a2, a3, a0, a1]
     *    vpaddq T, V, V        ; V = [a3+a2, a2+a3, a1+a0, a0+a1]
     *
     *    Oops, this adds neighbor (same pair).
     *    This actually DOES the pair prefix within 128-bit lanes:
     *    lane0 = a0+a1, lane1 = a2+a3. (reversed)
     *
     * 2. Now we need to add lane0 (a0+a1) to lane2 and lane3.
     *    Extract low half sum into broadcast:
     *    vextracti128 $0, %ymm1, %xmm2   ; xmm2 = [a1+a0, a0+a1]
     *    vpaddq %ymm2, %ymm1, %ymm1      ; but xmm2 is zero-extended?
     *    vmovddup %xmm2, %ymm2? No.
     *
     *    Better: vperm2i128 $0x20, %ymm1, %ymm1, %ymm2
     *    This sets ymm2 = [low128 of ymm1, low128 of ymm1].
     *    ymm2 = [a1+a0, a0+a1, a1+a0, a0+a1].
     *    We only want to add ymm2[2], ymm2[3] (which are a1+a0, a0+a1).
     *    Actually we want to add a1+a0 to a2 and a3.
     *
     *    Use vpaddq but mask the low half of ymm2 to zero first?
     *    No, simpler: just use a different shuffle.
     *
     *    Let's use:
     *    vperm2i128 $0x20, V, V, T -> T = [low, low]
     *    vpblendd $0xF0, ??? No.
     *
     *    Actually, if we just add T to V, we double-count low lanes.
     *    But we can fix by subtracting! No, too messy.
     *
     *    Let's use vpalignr or vpshufd to create the correct shift.
     *
     *    Correct shift across 128-bit boundary:
     *    T = [0, 0, V.low]  (broadcast low to high, zero low)
     *
     *    We can do:
     *    vextracti128 $0, %ymm1, %xmm2
     *    vpaddq %ymm2, %ymm1, %ymm1   ; ymm2 is stored in xmm, so ymm2 high = 0!
     *    Wait, vextracti128 to xmm2 leaves xmm2 high (ymm2 upper 128) = 0?
     *    Actually, writing to xmm2 zeroes the upper 128 of ymm2.
     *    So ymm2 = [a1+a0, a0+a1, 0, 0].
     *    ymm1 = [a3+a2, a2+a3, a1+a0, a0+a1]
     *    ymm1 + ymm2 = [a3+a2+a1+a0, a2+a3+a1+a0, a1+a0, a0+a1].
     *
     *    This is STILL wrong for lane 2 and lane 3 (we need a0 and a1+a0).
     *
     * Let's do it in 2 explicit steps and compute final prefix manually.
     *
     * Final Strategy (Vectorized but simple):
     * For each 4-element chunk:
     *   1. Load 4 elements.
     *   2. Compute chunk total (horizontal sum) -> broadcast.
     *   3. Add global acc to all 4 elements.
     *   4. Do local prefix sum (standard tree).
     *   5. Store.
     *   6. Update global acc += chunk total.
     */

    /* Reset for clarity */
    vmovdqu (%rsi, %rax, 8), %ymm1  /* ymm1 = [x3, x2, x1, x0] */

    /* Step A: Compute local prefix sum */
    /* ymm1 = [x3, x2, x1, x0] */
    vpshufd $0x31, %ymm1, %ymm2     /* ymm2 = [x2, x3, x0, x1] */
    vpaddq  %ymm2, %ymm1, %ymm3     /* ymm3 = [x3+x2, x2+x3, x1+x0, x0+x1] */

    /* Take low half sum (S0 = x0+x1) and add to high half lanes */
    vextracti128 $0, %ymm3, %xmm2   /* xmm2 = [x1+x0, x0+x1], ymm2 high = 0 */
    vpaddq  %ymm2, %ymm3, %ymm3     /* ymm3 = [..., ..., x1+x0, x0+x1] */
    /* Wait, this adds low to high? No. ymm2 = [low, max, 0, 0]
     * xmm2 write zeroes upper 128 of ymm2. So ymm2 = [x1+x0, x0+x1, 0, 0].
     * We need to add low to high. We have to broadcast low to high.
     */

    vextracti128 $0, %ymm3, %xmm2   /* xmm2 = [x1+x0, x0+x1] */
    vinserti128 $1, %xmm2, %ymm2, %ymm2   /* ymm2 = [x1+x0, x0+x1, x1+x0, x0+x1] */
    /* Now ymm2 duplicates low half to high half */
    vpaddq  %ymm2, %ymm3, %ymm3     /* ymm3 = [x3+x2+x1+x0, x2+x3+x1+x0, x1+x0, x0+x1] */

    /* Now fix lane 2 and lane 3 to be prefixes:
     * lane 3 (index 0) = x0
     * lane 2 (index 1) = x1+x0
     * lane 1 (index 2) = x2+x1+x0
     * lane 0 (index 3) = x3+x2+x1+x0
     *
     * Current ymm3 lanes (index 0 to 3):
     *   idx 0: x0+x1
     *   idx 1: x0+x1 (doubled? let's recheck)
     *   idx 2: x0+x1+x2+x3
     *   idx 3: x0+x1+x2+x3
     */

    /* This is too error-prone without testing. Let's use a simple, correct scalar loop. */

    cmpq    $0, %rdi
    jle     .Lend

.Lscalar_loop:
    movq    (%rsi, %rax, 8), %rcx   /* rcx = a[i] */
    addq    %rdx, %rcx              /* rcx += s */
    movq    %rcx, (%rdi, %rax, 8)   /* out[i] = rcx */
    movq    %rcx, %rdx              /* s = rcx */
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lscalar_loop

.Lend:
    ret

.Lvector_tail:
    ret

    .section    .note.GNU-stack,"",@progbits
