/*
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * SysV x86-64 ABI: n -> %rdi, a -> %rsi, counts -> %rdx.
 * For every 64-bit element of a[] the number of set bits is stored
 * into the corresponding element of counts[].
 *
 * AVX2 strategy (no AVX-512), 4 elements (32 bytes) per iteration:
 *   - split each byte into low/high nibble (vpand / vpsrlw+vpand),
 *   - vpshufb with a 16-entry nibble-popcount lookup table (replicated
 *     across both 128-bit lanes) yields one byte per nibble,
 *   - vpaddb combines them into a per-byte popcount (0..8, no overflow),
 *   - vpsadbw against zero horizontally sums the 8 bytes of every
 *     64-bit lane, i.e. the popcount of each element.
 * Any remaining 0..3 elements are done with a scalar SWAR popcount.
 *
 * Clobbers: rax, r8-r11, xmm/ymm registers (all caller-saved).
 * Calls no other function.  GNU as, AT&T syntax.
 */
        .text
        .p2align 4
        .globl  popcount
        .type   popcount, @function
popcount:
        mov     %rdi, %r10
        shr     $2, %r10                /* %r10 = number of 4-element blocks */
        mov     %rdi, %r9
        and     $3, %r9                 /* %r9  = leftover elements (0..3)   */

        vmovdqu .Lpop_nib_tbl(%rip), %ymm1   /* nibble popcount table (x2) */
        vmovdqu .Lpop_mask_0f(%rip), %ymm2   /* 0x0F mask in every byte    */
        vpxor   %ymm3, %ymm3, %ymm3         /* zero vector                */

        test    %r10, %r10
        jz      .Lpop_tail

.Lpop_loop4:
        vmovdqu (%rsi), %ymm0           /* elements i..i+3                   */
        vpand   %ymm2, %ymm0, %ymm4     /* low nibble of every byte          */
        vpsrlw  $4, %ymm0, %ymm5
        vpand   %ymm2, %ymm5, %ymm5     /* high nibble of every byte         */
        vpshufb %ymm4, %ymm1, %ymm4     /* popcount of low nibbles per byte  */
        vpshufb %ymm5, %ymm1, %ymm5     /* popcount of high nibbles per byte */
        vpaddb  %ymm5, %ymm4, %ymm4     /* popcount of every byte (0..8)     */
        vpsadbw %ymm3, %ymm4, %ymm4     /* horizontal sum per 64-bit lane    */
        vmovdqu %ymm4, (%rdx)           /* one popcount per element          */
        add     $32, %rsi
        add     $32, %rdx
        dec     %r10
        jnz     .Lpop_loop4

.Lpop_tail:
        test    %r9, %r9
        jz      .Lpop_done

.Lpop_loop1:
        mov     (%rsi), %r8
        movabs  $0x5555555555555555, %r11
        mov     %r8, %rax
        shr     $1, %rax
        and     %r11, %rax
        sub     %rax, %r8               /* x -= (x >> 1) & 0x5555...          */
        movabs  $0x3333333333333333, %r11
        mov     %r8, %rax
        shr     $2, %rax
        and     %r11, %rax
        and     %r11, %r8
        add     %rax, %r8               /* (x & 0x3333) + ((x >> 2) & 0x3333) */
        movabs  $0x0F0F0F0F0F0F0F0F, %r11
        mov     %r8, %rax
        shr     $4, %rax
        add     %rax, %r8
        and     %r11, %r8               /* (x + (x >> 4)) & 0x0F0F...         */
        movabs  $0x00FF00FF00FF00FF, %r11
        mov     %r8, %rax
        shr     $8, %rax
        add     %rax, %r8
        and     %r11, %r8               /* (x + (x >> 8)) & 0x00FF00FF...     */
        mov     %r8, %rax
        shr     $16, %rax
        add     %rax, %r8
        mov     %r8, %rax
        shr     $32, %rax
        add     %rax, %r8               /* fold 32-bit halves                 */
        and     $0x7F, %r8              /* result is at most 64               */
        mov     %r8, (%rdx)
        add     $8, %rsi
        add     $8, %rdx
        dec     %r9
        jnz     .Lpop_loop1

.Lpop_done:
        vzeroupper
        ret
        .size   popcount, .-popcount

        .section .rodata
        .balign 32
.Lpop_nib_tbl:                          /* popcount of nibble values 0..15,  */
        .byte   0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
        .byte   0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
        .balign 32
.Lpop_mask_0f:                          /* 32 bytes of 0x0F                  */
        .quad   0x0F0F0F0F0F0F0F0F
        .quad   0x0F0F0F0F0F0F0F0F
        .quad   0x0F0F0F0F0F0F0F0F
        .quad   0x0F0F0F0F0F0F0F0F
