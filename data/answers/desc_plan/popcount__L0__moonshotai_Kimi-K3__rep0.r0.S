/* popcount.S
 *
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * System V AMD64: rdi = n, rsi = a, rdx = counts.
 *
 * Main loop: AVX2, 4 elements (32 bytes) per iteration.
 *   per-byte popcount via 16-entry nibble LUT (vpshufb), then
 *   vpsadbw against zero to sum the 8 bytes of each qword lane.
 * Tail (n % 4 elements): scalar SWAR popcount.
 * Leaf function: no calls, no stack traffic, no callee-saved registers used.
 */

    .text
    .globl  popcount
    .type   popcount, @function
popcount:
    movq    %rdi, %rcx
    shrq    $2, %rcx                    /* rcx = n >> 2 : vector blocks  */
    movq    %rdi, %r8
    andq    $3, %r8                     /* r8  = n & 3  : tail elements  */

    testq   %rcx, %rcx
    je      .Ltail_setup                /* n < 4: skip vector part       */

    vmovdqa .LC0(%rip), %ymm0           /* nibble popcount LUT, x2 lanes */
    vmovdqa .LC1(%rip), %ymm1           /* 0x0F in every byte            */
    vpxor   %ymm2, %ymm2, %ymm2         /* all zeros                     */

    .p2align 4
.Lvec_loop:
    vmovdqu (%rsi), %ymm3               /* 4 qwords of a[]               */
    vpand   %ymm1, %ymm3, %ymm4         /* low nibbles                   */
    vpsrlw  $4, %ymm3, %ymm5
    vpand   %ymm1, %ymm5, %ymm5         /* high nibbles                  */
    vpshufb %ymm4, %ymm0, %ymm4         /* popcount(low nibble)          */
    vpshufb %ymm5, %ymm0, %ymm5         /* popcount(high nibble)         */
    vpaddb  %ymm5, %ymm4, %ymm4         /* per-byte popcounts (0..8)     */
    vpsadbw %ymm2, %ymm4, %ymm4         /* per-qword popcounts (0..64)   */
    vmovdqu %ymm4, (%rdx)               /* 4 counts                      */
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jne     .Lvec_loop

.Ltail_setup:
    testq   %r8, %r8
    je      .Ldone                      /* no remaining elements         */

    movabsq $0x5555555555555555, %r9
    movabsq $0x3333333333333333, %r10
    movabsq $0x0F0F0F0F0F0F0F0F, %r11
    movabsq $0x0101010101010101, %rcx

    .p2align 4
.Ltail_loop:
    movq    (%rsi), %rax                /* v = a[i]                      */
    movq    %rax, %rdi
    shrq    $1, %rdi
    andq    %r9, %rdi
    subq    %rdi, %rax                  /* v -= (v >> 1) & 0x55..        */
    movq    %rax, %rdi
    andq    %r10, %rax
    shrq    $2, %rdi
    andq    %r10, %rdi
    addq    %rdi, %rax                  /* sums in 2-bit fields          */
    movq    %rax, %rdi
    shrq    $4, %rdi
    addq    %rdi, %rax
    andq    %r11, %rax                  /* per-byte sums                 */
    imulq   %rcx, %rax                  /* total lands in top byte       */
    shrq    $56, %rax                   /* rax = popcount(v), 0..64      */
    movq    %rax, (%rdx)                /* counts[i]                     */
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r8
    jne     .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size   popcount, .-popcount

    .section .rodata
    .p2align 5
.LC0:                                   /* popcount LUT, duplicated per 128-bit lane */
    .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.LC1:                                   /* 0x0F in every byte            */
    .byte   15,15,15,15,15,15,15,15,15,15,15,15,15,15,15,15
    .byte   15,15,15,15,15,15,15,15,15,15,15,15,15,15,15,15

    .section .note.GNU-stack,"",@progbits
