/* popcount(long n, const unsigned long *a, long *counts)
 *
 * Computes for each i in [0, n):  counts[i] = number of set bits in a[i].
 *
 * Strategy:
 *   - Main loop: 4 words (32 bytes) per iteration with AVX2.
 *       nibble lookup table  tbl[k] = popcount(k), k = 0..15
 *       byte popcount = tbl[low nibble] + tbl[high nibble]   (0..8)
 *       64-bit lane popcount = vpsadbw against zero          (0..64)
 *       The result is exactly what has to be stored as a `long`, so the
 *       256-bit result vector is written straight into counts.
 *   - Tail: the remaining n & 3 words are counted with Kernighan's trick
 *       (v &= v - 1), matching the reference implementation exactly.
 *
 * Registers: rdi = n, rsi = a, rdx = counts   (System V AMD64)
 *   rcx = vector block counter (n >> 2)
 *   r8  = tail word counter (n & 3)
 *   rsi/rdx are advanced in step (both element sizes are 8 bytes)
 *   rax/r9/r10 are the scalar tail's word, counter and scratch.
 */

        .section .rodata, "a", @progbits
        .balign 32
nibble_tbl:
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
half_mask:
        .byte 0x0F

        .text
        .globl  popcount
        .type   popcount, @function
        .balign 16
popcount:
        /* q = n >> 2 , r = n & 3 */
        movq    %rdi, %r8
        andq    $3, %r8
        movq    %rdi, %rcx
        shrq    $2, %rcx

        /* loop-invariant vectors:
             ymm3 = nibble popcount table in both 128-bit halves
             ymm4 = 0x0F mask
             ymm5 = zero (baseline for vpsadbw)                        */
        vbroadcasti128  nibble_tbl(%rip), %ymm3
        vpbroadcastb    half_mask(%rip), %ymm4
        vpxor   %ymm5, %ymm5, %ymm5

        testq   %rcx, %rcx
        je      .Ltail

        .balign 16
.Lvloop:
        vmovdqu (%rsi), %ymm0               /* 4 x unsigned long        */
        vpand   %ymm4, %ymm0, %ymm1         /* low nibbles of every byte */
        vpsrlw  $4, %ymm0, %ymm0            /* high nibbles land in the
                                               low nibble of each byte   */
        vpand   %ymm4, %ymm0, %ymm2         /* high nibbles              */
        vpshufb %ymm1, %ymm3, %ymm1         /* popcount of low nibbles   */
        vpshufb %ymm2, %ymm3, %ymm2         /* popcount of high nibbles  */
        vpaddb  %ymm2, %ymm1, %ymm1         /* per byte: 0..8, no overflow */
        vpsadbw %ymm5, %ymm1, %ymm0         /* per 64-bit lane: 0..64    */
        vmovdqu %ymm0, (%rdx)               /* counts[4b .. 4b+3]        */

        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rcx
        jne     .Lvloop

.Ltail:
        testq   %r8, %r8
        je      .Ldone

        .balign 16
.Ltloop:
        movq    (%rsi), %rax                /* v = a[i]                  */
        addq    $8, %rsi
        xorl    %r9d, %r9d                  /* c = 0                     */

.Lkloop:                                    /* Kernighan: v &= v - 1     */
        testq   %rax, %rax
        je      .Lkdone
        leaq    -1(%rax), %r10
        andq    %r10, %rax
        incq    %r9
        jmp     .Lkloop

.Lkdone:
        movq    %r9, (%rdx)                 /* counts[i] = c             */
        addq    $8, %rdx
        decq    %r8
        jne     .Ltloop

.Ldone:
        vzeroupper
        ret
        .size   popcount, .-popcount

        .section .note.GNU-stack, "", @progbits
