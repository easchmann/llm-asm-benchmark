/* void popcount(long n, const unsigned long *a, long *counts)
 *
 * System V AMD64: rdi = n, rsi = a, rdx = counts
 *
 * Strategy:
 *   - Vectorized loop (AVX2) processes 4 x 64-bit elements at a time.
 *     Per-byte popcounts are computed with a nibble lookup table via
 *     vpshufb, then the 8 per-byte counts of each qword lane are
 *     summed horizontally with vpsadbw, giving the popcount
 *     directly in each 64-bit lane.
 *   - Tail elements (n % 4) are processed scalar using the classic
 *     Kernighan trick: repeatedly clear the lowest set bit.
 *
 * Note: the vectorized loop is top-tested (while-loop); if n < 4
 * it is skipped entirely so no out-of-bounds reads/writes occur.
 */

    .text
    .globl  popcount
    .type   popcount, @function
popcount:
    /* r11 = a + n*8  (end of a) */
    mov     %rdi, %r11
    shl     $3, %r11
    add     %rsi, %r11

    /* rax = a + (n & ~3)*8  (end of the vectorized portion) */
    mov     %rdi, %rax
    and     $-4, %rax
    shl     $3, %rax
    add     %rsi, %rax

    /* Load constants */
    vpxor   %xmm3, %xmm3, %xmm3          /* ymm3 = zero */
    vmovdqa .Llut(%rip), %ymm4            /* nibble popcount LUT */
    vmovdqa .Lmask0f(%rip), %ymm5         /* 0x0f in every byte */

    /* Skip vectorized loop entirely when there are fewer than 4 elements */
    cmp     %rax, %rsi
    jae     .Ltail_loop

.Lvec_loop:
    vmovdqu (%rsi), %ymm0                 /* load 4 qwords */
    vmovdqa %ymm0, %ymm1
    vpsrlw  $4, %ymm1, %ymm1              /* high nibbles -> low position */
    vpand   %ymm5, %ymm1, %ymm1           /* isolate high nibbles */
    vpand   %ymm5, %ymm0, %ymm0           /* isolate low nibbles */
    /* vpshufb: first operand holds the shuffle indices, second is the
       lookup table: dst[i] = table[indices[i] & 0x0f]                  */
    vpshufb %ymm0, %ymm4, %ymm2           /* popcount of low nibbles */
    vpshufb %ymm1, %ymm4, %ymm0           /* popcount of high nibbles */
    vpaddb  %ymm2, %ymm0, %ymm0           /* per-byte popcount (0..8) */
    vpsadbw %ymm3, %ymm0, %ymm0           /* horizontal byte sums -> per-qword popcount */
    vmovdqu %ymm0, (%rdx)                 /* store 4 counts */
    add     $32, %rsi
    add     $32, %rdx
    cmp     %rax, %rsi
    jb      .Lvec_loop

    /* Scalar tail: up to 3 remaining elements */
.Ltail_loop:
    mov     (%rsi), %rax                  /* v = a[i] */
    xor     %ecx, %ecx                    /* c = 0 */
1:  test    %rax, %rax
    jz      2f
    lea     -1(%rax), %r10                /* v - 1 */
    and     %r10, %rax                    /* v &= v - 1 */
    inc     %rcx
    jmp     1b
2:  mov     %rcx, (%rdx)                  /* counts[i] = c */
    add     $8, %rsi
    add     $8, %rdx
    cmp     %r11, %rsi
    jb      .Ltail_loop

    vzeroupper
    ret
.Lfunc_end:
    .size   popcount, .Lfunc_end - popcount

    .section .rodata
    .align  32
.Llut:
    /* popcount of nibble values 0..15, repeated for both 128-bit lanes */
    .byte   0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte   0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
.Lmask0f:
    .quad   0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f
    .quad   0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f
