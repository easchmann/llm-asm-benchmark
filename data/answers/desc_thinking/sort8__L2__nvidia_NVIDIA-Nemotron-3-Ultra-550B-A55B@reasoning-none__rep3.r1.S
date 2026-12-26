.section .text
.align 16
.globl sort8
.type sort8, @function

sort8:
    /* rdi = n (number of elements, multiple of 8)
       rsi = a (pointer to array of long) */
    testq %rdi, %rdi
    jz .Ldone

.Lloop:
    /* Load 8 elements (64 bytes) from memory into YMM4 */
    vmovdqu (%rsi), %ymm4

    /* ===== Bitonic sort network for 8 elements ===== */

    /* Stage 1: Compare-swap adjacent pairs (distance 1) */
    /* Permute to get neighbors: [a1,a0,a3,a2,a5,a4,a7,a6] */
    vpermq $0x4e, %ymm4, %ymm5          /* 0x4e = 01 00 11 10 per 64-bit lane */
    vminpd %ymm5, %ymm4, %ymm6          /* min = min(a, permuted) */
    vmaxpd %ymm5, %ymm4, %ymm7          /* max = max(a, permuted) */
    /* Blend back: even lanes from min, odd lanes from max */
    vblendpd $0x55, %ymm7, %ymm6, %ymm4 /* 0x55 = 01010101 */

    /* Stage 2: Compare-swap distance 2 */
    vpermq $0xb1, %ymm4, %ymm5          /* 0xb1 = 10 11 00 01 per lane -> swap pairs */
    vminpd %ymm5, %ymm4, %ymm6
    vmaxpd %ymm5, %ymm4, %ymm7
    vblendpd $0x33, %ymm7, %ymm6, %ymm4 /* 0x33 = 00110011 */

    /* Stage 3: Compare-swap distance 4 (cross-lane) */
    vperm2i128 $0x01, %ymm4, %ymm4, %ymm5  /* swap 128-bit halves */
    vminpd %ymm5, %ymm4, %ymm6
    vmaxpd %ymm5, %ymm4, %ymm7
    vblendpd $0x0f, %ymm7, %ymm6, %ymm4    /* 0x0f = 00001111 */

    /* ===== Merge stages for bitonic sequence ===== */
    /* After stage 3, we have two sorted 4-element sequences (bitonic) */
    /* Now merge them */

    /* Merge step 1: compare-swap distance 4 (already done above as stage 3) */

    /* Merge step 2: compare-swap distance 2 */
    vpermq $0xb1, %ymm4, %ymm5
    vminpd %ymm5, %ymm4, %ymm6
    vmaxpd %ymm5, %ymm4, %ymm7
    vblendpd $0x33, %ymm7, %ymm6, %ymm4

    /* Merge step 3: compare-swap distance 1 */
    vpermq $0x4e, %ymm4, %ymm5
    vminpd %ymm5, %ymm4, %ymm6
    vmaxpd %ymm5, %ymm4, %ymm7
    vblendpd $0x55, %ymm7, %ymm6, %ymm4

    /* Store sorted 8 elements back to memory */
    vmovdqu %ymm4, (%rsi)

    /* Advance to next group */
    addq $64, %rsi
    subq $8, %rdi
    jnz .Lloop

.Ldone:
    vzeroupper
    ret

.size sort8, .-sort8
