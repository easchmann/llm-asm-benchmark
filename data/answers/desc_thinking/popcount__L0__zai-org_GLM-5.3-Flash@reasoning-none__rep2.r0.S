/*
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * counts[i] = popcount(a[i])  for i in [0, n).
 *
 * Vector kernel (AVX2, no AVX-512, no POPCNT instruction):
 *   Processes 4 x 64-bit elements (32 bytes) per iteration.
 *   - Low and high nibble of every byte are extracted and run through a
 *     16-entry popcount lookup table (vpshufb).
 *   - The two nibble counts are added byte-wise (vpaddb) -> popcount of
 *     every byte (0..8).
 *   - vpsadbw against a zero vector horizontally sums the 8 byte counts
 *     of each 64-bit lane; the result (0..64) sits zero-extended in the
 *     low 16 bits of each 64-bit lane, i.e. exactly the element popcount.
 *   - The four 64-bit values are stored directly to counts[].
 *
 * Tail (n & 3 elements, at most 3): scalar SWAR popcount
 * (Hacker's Delight bit-trick; 64-bit multiply-sum variant).
 *
 * System V AMD64: n -> rdi, a -> rsi, counts -> rdx.  All registers used
 * are caller-saved; no stack, no calls.
 */

        .text
        .globl  popcount
        .type   popcount, @function
        .p2align 4
popcount:
        mov     %rdi, %r8               /* r8 = n (saved)                     */
        shr     $2, %rdi                /* rdi = number of 32-byte blocks     */
        vmovdqa popcount_lut(%rip), %ymm5 /* nibble popcount LUT, both lanes  */
        vmovdqa popcount_mask(%rip), %ymm6 /* 0x0f in every byte              */
        vpxor   %ymm7, %ymm7, %ymm7     /* constant 0                         */

        test    %rdi, %rdi
        jz      .Ltail

.Lloop:                                 /* handle elements i .. i+3           */
        vmovdqu (%rsi), %ymm0           /* x = a[i..i+3]                      */
        vpand   %ymm6, %ymm0, %ymm1     /* low nibble of every byte           */
        vpsrlw  $4, %ymm0, %ymm2        /* x >> 4 (per word)                  */
        vpand   %ymm6, %ymm2, %ymm2     /* this removes cross-byte bleed -> high nibbles */
        vpshufb %ymm1, %ymm5, %ymm3     /* popcount of low nibbles (0..4)     */
        vpshufb %ymm2, %ymm5, %ymm2     /* popcount of high nibbles (0..4)    */
        vpaddb  %ymm2, %ymm3, %ymm3     /* popcount of every byte (0..8)      */
        vpsadbw %ymm7, %ymm3, %ymm4     /* sum of 8 bytes per 64-bit lane = popcount(a[i]) */
        vmovdqu %ymm4, (%rdx)           /* counts[i..i+3]                     */
        add     $32, %rsi
        add     $32, %rdx
        dec     %rdi
        jnz     .Lloop

.Ltail:                                 /* remaining n & 3 elements, scalar   */
        mov     %r8, %r9
        and     $3, %r9                 /* r9 = leftover element count (0..3) */
        jz      .Ldone
        movabs  $0x5555555555555555, %r10
        movabs  $0x3333333333333333, %r11
        movabs  $0x0f0f0f0f0f0f0f0f, %rcx
        movabs  $0x0101010101010101, %rdi
.Ltloop:
        mov     (%rsi), %rax            /* v = a[i]                           */
        mov     %rax, %r8
        shr     $1, %r8
        and     %r10, %r8
        sub     %r8, %rax               /* v = v - ((v >> 1) & 0x5555...)     */
        mov     %rax, %r8
        shr     $2, %r8
        and     %r11, %r8
        and     %r11, %rax
        add     %r8, %rax               /* v = (v & 0x3333...) + ((v>>2) & 0x3333...) */
        mov     %rax, %r8
        shr     $4, %r8
        add     %r8, %rax
        and     %rcx, %rax              /* v = (v + (v>>4)) & 0x0f0f...  (byte popcounts) */
        imul    %rdi, %rax              /* multiply by 0x0101... sums bytes   */
        shr     $56, %rax               /* top byte = total popcount          */
        mov     %rax, (%rdx)
        add     $8, %rsi
        add     $8, %rdx
        dec     %r9
        jnz     .Ltloop

.Ldone:
        vzeroupper
        ret
        .size   popcount, .-popcount

        .section .rodata
        .p2align 5
popcount_lut:                           /* popcount of nibble values 0..15    */
        .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
        .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
        .p2align 5
popcount_mask:                          /* 0x0f in every byte                 */
        .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
        .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
        .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
        .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
