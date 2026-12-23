/*
 * void popcount(long n, const unsigned long *a, long *counts);
 *
 * counts[i] = number of set bits in a[i]  (0..64), as a 64-bit long.
 *
 * Algorithm (AVX2, 4 elements per iteration):
 *   1) nibble popcount lookup with vpshufb:
 *        low  = table[x & 0x0F]
 *        high = table[x >> 4]
 *      sum of the two = popcount of that byte (fits in 8, no overflow)
 *   2) vpsadbw against zero adds the 8 byte-popcounts of each 64-bit lane,
 *      placing the total in the low 16 bits of that lane.  Each 64-bit lane
 *      therefore holds exactly the element's popcount, so the whole 32-bit
 *      vector can be stored directly into counts[] as four 64-bit longs.
 *   The 1..3 leftover elements are handled one at a time with 128-bit ops.
 *
 * System V AMD64 ABI: rdi = n, rsi = a, rdx = counts.  Only caller-saved
 * registers are used; no calls are made.
 */

        .text
        .globl  popcount
        .type   popcount, @function
        .balign 16
popcount:
        vbroadcasti128  .Ltab(%rip), %ymm4    /* nibble popcount table, both lanes */
        vbroadcasti128  .Lmask(%rip), %ymm5   /* 0x0F in every byte               */
        vpxor           %ymm6, %ymm6, %ymm6   /* zero                             */

        movq    %rdi, %rcx
        andq    $3, %rcx                      /* rcx = tail count, n % 4          */
        movq    %rdi, %r8
        shrq    $2, %r8                       /* r8  = n / 4                      */
        je      .Ltail

        .balign 16
.Lloop:
        vmovdqu (%rsi), %ymm0                 /* load 4 unsigned longs            */

        vpand   %ymm5, %ymm0, %ymm1           /* low nibbles                      */
        vpsrlw  $4, %ymm0, %ymm2
        vpand   %ymm5, %ymm2, %ymm2           /* high nibbles (bytes never cross) */

        vpshufb %ymm1, %ymm4, %ymm1           /* popcount of low  nibbles         */
        vpshufb %ymm2, %ymm4, %ymm2           /* popcount of high nibbles         */
        vpaddb  %ymm2, %ymm1, %ymm1           /* popcount of each byte            */
        vpsadbw %ymm6, %ymm1, %ymm1           /* sum per 64-bit lane -> long      */

        vmovdqu %ymm1, (%rdx)                 /* counts[i..i+3]                   */

        addq    $32, %rsi
        addq    $32, %rdx
        decq    %r8
        jnz     .Lloop

.Ltail:
        testq   %rcx, %rcx
        je      .Ldone

.Ltailloop:
        vmovq   (%rsi), %xmm0                 /* one element, zero extended       */
        vpand   %ymm5, %ymm0, %ymm1
        vpsrlw  $4, %ymm0, %ymm2
        vpand   %ymm5, %ymm2, %ymm2
        vpshufb %ymm1, %ymm4, %ymm1
        vpshufb %ymm2, %ymm4, %ymm2
        vpaddb  %ymm2, %ymm1, %ymm1
        vpsadbw %ymm6, %ymm1, %ymm1
        vmovq   %xmm1, (%rdx)                 /* store one long                   */

        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rcx
        jnz     .Ltailloop

.Ldone:
        vzeroupper
        ret
        .size   popcount, .-popcount

        .section        .rodata
        .balign 16
.Ltab:                                          /* popcount of 0..15               */
        .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lmask:                                         /* 0x0F x 16                       */
        .fill   16, 1, 0x0F

        .section        .note.GNU-stack,"",@progbits
