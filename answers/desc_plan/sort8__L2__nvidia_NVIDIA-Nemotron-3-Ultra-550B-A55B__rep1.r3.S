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
     * xmm0-xmm7 hold the 8 elements of the current group (low 64 bits each).
     * xmm8, xmm9 are temporaries for mask and xor.
     * All XMM/YMM registers are caller-saved, no need to preserve.
     */
.Lloop:
    /* Load 8 elements (64 bytes) into xmm0-xmm7.
     * Zero each register first because vmovq only writes the low 64 bits.
     */
    vpxor   %xmm0, %xmm0, %xmm0
    vmovq   (%rsi), %xmm0
    vpxor   %xmm1, %xmm1, %xmm1
    vmovq   8(%rsi), %xmm1
    vpxor   %xmm2, %xmm2, %xmm2
    vmovq   16(%rsi), %xmm2
    vpxor   %xmm3, %xmm3, %xmm3
    vmovq   24(%rsi), %xmm3
    vpxor   %xmm4, %xmm4, %xmm4
    vmovq   32(%rsi), %xmm4
    vpxor   %xmm5, %xmm5, %xmm5
    vmovq   40(%rsi), %xmm5
    vpxor   %xmm6, %xmm6, %xmm6
    vmovq   48(%rsi), %xmm6
    vpxor   %xmm7, %xmm7, %xmm7
    vmovq   56(%rsi), %xmm7

    /* ----- 20-comparator bitonic sorting network for 8 elements -----
     * Each comparator (i,j) with i<j is implemented via the branchless
     * min/max XOR trick:
     *   vpcmpgtq  a, b, mask       # mask = (a > b) ? -1 : 0  (signed)
     *   vpxor     a, b, tmp        # tmp = a ^ b
     *   vpand     mask, tmp, tmp   # tmp &= mask
     *   vpxor     tmp, a, a        # a = min(a,b)
     *   vpxor     tmp, b, b        # b = max(a,b)
     * This works on full 128-bit lanes; high 64 bits stay zero.
     */
    .macro CMP_SWAP a b
        vpcmpgtq \a, \b, %xmm8      /* %xmm8 = (\a > \b) */
        vpxor    \a, \b, %xmm9      /* %xmm9 = \a ^ \b */
        vpand    %xmm8, %xmm9, %xmm9 /* %xmm9 &= %xmm8 */
        vpxor    %xmm9, \a, \a      /* \a = min */
        vpxor    %xmm9, \b, \b      /* \b = max */
    .endm

    /* Stage 1: sort pairs (0,1) (2,3) (4,5) (6,7) */
    CMP_SWAP %xmm0, %xmm1
    CMP_SWAP %xmm2, %xmm3
    CMP_SWAP %xmm4, %xmm5
    CMP_SWAP %xmm6, %xmm7

    /* Stage 2: merge pairs into 4-element bitonic sequences
     * (0,2) (1,3) (4,6) (5,7) */
    CMP_SWAP %xmm0, %xmm2
    CMP_SWAP %xmm1, %xmm3
    CMP_SWAP %xmm4, %xmm6
    CMP_SWAP %xmm5, %xmm7

    /* Stage 3: sort middle of each 4-element bitonic
     * (1,2) (5,6) */
    CMP_SWAP %xmm1, %xmm2
    CMP_SWAP %xmm5, %xmm6

    /* Stage 4: merge two 4-element bitonic into 8-element bitonic
     * (0,4) (1,5) (2,6) (3,7) */
    CMP_SWAP %xmm0, %xmm4
    CMP_SWAP %xmm1, %xmm5
    CMP_SWAP %xmm2, %xmm6
    CMP_SWAP %xmm3, %xmm7

    /* Stage 5: sort middle
     * (1,2) (3,4) (5,6) */
    CMP_SWAP %xmm1, %xmm2
    CMP_SWAP %xmm3, %xmm4
    CMP_SWAP %xmm5, %xmm6

    /* Stage 6: sort middle
     * (2,3) (4,5) */
    CMP_SWAP %xmm2, %xmm3
    CMP_SWAP %xmm4, %xmm5

    /* Stage 7: final comparator
     * (3,4) */
    CMP_SWAP %xmm3, %xmm4

    /* ----- End of sorting network ----- */

    /* Store sorted elements back to memory (low 64 bits of each xmm) */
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
