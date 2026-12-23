/*
 * sort8 - sort each group of 8 long integers in place using AVX2
 *
 * void sort8(long n, long *a);
 *
 * n is a positive multiple of 8.
 * a points to an array of n int64_t elements.
 * Each contiguous block of 8 elements is sorted independently.
 */
.section .text
.globl sort8
.type sort8, @function
sort8:
    /* System V AMD64 ABI: n in RDI, a in RSI */
    mov     %rdi, %rcx            /* rcx = n */
    shr     $3, %rcx              /* rcx = n/8 (number of groups) */
    test    %rcx, %rcx
    jz      .Ldone

    /* We'll use XMM registers for the sorting network.
     * xmm0-xmm7 hold the 8 elements of the current group.
     * xmm8, xmm9 are temporaries.
     * All XMM/YMM registers are caller-saved, no need to preserve.
     */
.Lloop:
    /* Load 8 elements (64 bytes) into xmm0-xmm7 */
    vmovq   (%rsi), %xmm0
    vmovq   8(%rsi), %xmm1
    vmovq   16(%rsi), %xmm2
    vmovq   24(%rsi), %xmm3
    vmovq   32(%rsi), %xmm4
    vmovq   40(%rsi), %xmm5
    vmovq   48(%rsi), %xmm6
    vmovq   56(%rsi), %xmm7

    /* ----- 19-comparator optimal sorting network for 8 elements -----
     * Each comparator (i,j) with i<j is implemented as:
     *   vpcmpgtq xmm8, xmm_i, xmm_j      # mask = (xmm_i > xmm_j)
     *   vpblendvb xmm9, xmm_i, xmm_j, xmm8  # xmm9 = min(xmm_i, xmm_j)
     *   vpblendvb xmm_i, xmm_j, xmm_i, xmm8 # xmm_i = max(xmm_i, xmm_j)  (uses old xmm_i via xmm9? No, need original)
     * Actually, vpblendvb selects bytes from second operand where mask has high bit set.
     * We want: min in xmm_i, max in xmm_j.
     * Sequence:
     *   vpcmpgtq %xmm_i, %xmm_j, %xmm8   # xmm8 = (xmm_i > xmm_j) ? -1 : 0
     *   vpblendvb %xmm_j, %xmm_i, %xmm8, %xmm9  # xmm9 = min (select from xmm_j where xmm_i > xmm_j)
     *   vpblendvb %xmm_i, %xmm_j, %xmm8, %xmm_i # xmm_i = max (select from xmm_i where xmm_i > xmm_j)
     *   vmovdqa %xmm9, %xmm_j            # xmm_j = min
     * But vpblendvb overwrites the first operand. We need original xmm_i for max.
     * So we copy xmm_i to xmm9 first? Or use a different order.
     * Better:
     *   vpcmpgtq %xmm_i, %xmm_j, %xmm8
     *   vpblendvb %xmm_j, %xmm_i, %xmm8, %xmm9  # xmm9 = min
     *   vpblendvb %xmm_i, %xmm_j, %xmm8, %xmm_i # xmm_i = max
     *   vmovdqa %xmm9, %xmm_j
     * This works because for max we select from xmm_i (original) where mask is set, else from xmm_j.
     * But after the first vpblendvb, xmm9 holds min. The second vpblendvb uses xmm_i (still original) and xmm_j (original) to produce max in xmm_i.
     * Then we move min to xmm_j.
     * This uses xmm8 as mask, xmm9 as temporary for min.
     */

    /* Stage 1: (0,1) (2,3) (4,5) (6,7) */
    .macro CMP_SWAP a b
        vpcmpgtq \a, \b, %xmm8
        vpblendvb \b, \a, %xmm8, %xmm9
        vpblendvb \a, \b, %xmm8, \a
        vmovdqa %xmm9, \b
    .endm

    CMP_SWAP %xmm0, %xmm1
    CMP_SWAP %xmm2, %xmm3
    CMP_SWAP %xmm4, %xmm5
    CMP_SWAP %xmm6, %xmm7

    /* Stage 2: (0,2) (1,3) (4,6) (5,7) */
    CMP_SWAP %xmm0, %xmm2
    CMP_SWAP %xmm1, %xmm3
    CMP_SWAP %xmm4, %xmm6
    CMP_SWAP %xmm5, %xmm7

    /* Stage 3: (1,2) (5,6) (0,4) (3,7) */
    CMP_SWAP %xmm1, %xmm2
    CMP_SWAP %xmm5, %xmm6
    CMP_SWAP %xmm0, %xmm4
    CMP_SWAP %xmm3, %xmm7

    /* Stage 4: (2,4) (3,5) */
    CMP_SWAP %xmm2, %xmm4
    CMP_SWAP %xmm3, %xmm5

    /* Stage 5: (1,2) (3,4) (5,6) */
    CMP_SWAP %xmm1, %xmm2
    CMP_SWAP %xmm3, %xmm4
    CMP_SWAP %xmm5, %xmm6

    /* Stage 6: (2,3) (4,5) */
    CMP_SWAP %xmm2, %xmm3
    CMP_SWAP %xmm4, %xmm5

    /* Stage 7: (3,4) */
    CMP_SWAP %xmm3, %xmm4

    /* ----- End of sorting network ----- */

    /* Store sorted elements back to memory */
    vmovq   %xmm0, (%rsi)
    vmovq   %xmm1, 8(%rsi)
    vmovq   %xmm2, 16(%rsi)
    vmovq   %xmm3, 24(%rsi)
    vmovq   %xmm4, 32(%rsi)
    vmovq   %xmm5, 40(%rsi)
    vmovq   %xmm6, 48(%rsi)
    vmovq   %xmm7, 56(%rsi)

    /* Next group */
    add     $64, %rsi
    dec     %rcx
    jnz     .Lloop

.Ldone:
    ret

.size sort8, .-sort8
