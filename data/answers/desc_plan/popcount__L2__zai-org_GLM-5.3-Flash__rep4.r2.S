/* void popcount(long n, const unsigned long *a, long *counts)
 *
 * rdi = n (>= 1)
 * rsi = a
 * rdx = counts
 *
 * counts[i] = popcount(a[i]) for 0 <= i < n.
 *
 * Main loop: AVX2, 4 x 64-bit lanes per iteration, SWAR popcount.
 * Tail loop: scalar, 1 element per iteration, SWAR popcount.
 */

    .text
    .globl popcount
    .type   popcount, @function
popcount:
    /* Build the four broadcast masks once. */
    vpbroadcastq .Lm1(%rip), %ymm3      /* 0x5555555555555555            */
    vpbroadcastq .Lm2(%rip), %ymm4      /* 0x3333333333333333            */
    vpbroadcastq .Lm4(%rip), %ymm5      /* 0x0F0F0F0F0F0F0F0F            */
    vpbroadcastq .Lmf(%rip), %ymm6      /* 0x00000000000000FF            */

    movabsq $0x0101010101010101, %r9    /* scalar multiplier for tail    */

    /* ---------------- main vector loop: while (rdi >= 4) ---------------- */
.Lmain:
    cmpq    $4, %rdi
    jb      .Ltail

    vmovdqu (%rsi), %ymm0               /* Y = a[0..3]                   */

    /* Y = Y - ((Y >> 1) & M1) */
    vpsrlq  $1, %ymm0, %ymm1
    vpand   %ymm3, %ymm1, %ymm1
    vpsubq  %ymm1, %ymm0, %ymm0

    /* Y = (Y & M2) + ((Y >> 2) & M2) */
    vpsrlq  $2, %ymm0, %ymm1
    vpand   %ymm4, %ymm0, %ymm0
    vpand   %ymm4, %ymm1, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0

    /* Y = (Y + (Y >> 4)) & M4 : each byte now holds its own bit count 0..8 */
    vpsrlq  $4, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpand   %ymm5, %ymm0, %ymm0

    /* Collapse bytes within each 64-bit lane. Every partial byte sum stays
       far below 255, so no carry ever crosses a byte boundary and the
       unmasked adds behave exactly like field-wise adds. */
    vpsrlw  $8, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpsrld  $16, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpsrlq  $32, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0

    /* Keep only the low byte of each lane: the lane's full popcount. */
    vpand   %ymm6, %ymm0, %ymm0

    vmovdqu %ymm0, (%rdx)

    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    jae     .Lmain

    /* ---------------- scalar tail loop: while (rdi > 0) ------------------ */
.Ltail:
    testq   %rdi, %rdi
    je      .Ldone
.Ltail_loop:
    movq    (%rsi), %r8

    /* r8 = r8 - ((r8 >> 1) & 0x5555...) */
    movq    %r8, %r10
    shrq    $1, %r10
    movabsq $0x5555555555555555, %r11
    andq    %r11, %r10
    subq    %r10, %r8

    /* r8 = (r8 & 0x3333...) + ((r8 >> 2) & 0x3333...) */
    movq    %r8, %r10
    shrq    $2, %r10
    movabsq $0x3333333333333333, %r11
    andq    %r11, %r10
    andq    %r11, %r8
    addq    %r10, %r8

    /* r8 = (r8 + (r8 >> 4)) & 0x0F0F... */
    movq    %r8, %r10
    shrq    $4, %r10
    movabsq $0x0F0F0F0F0F0F0F0F, %r11
    addq    %r10, %r8
    andq    %r11, %r8

    /* total byte sum in the top byte */
    imulq   %r9, %r8
    shrq    $56, %r8

    movq    %r8, (%rdx)

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .Ltail_loop

.Ldone:
    vzeroupper
    ret
.Lend_popcount:
    .size   popcount, .Lend_popcount - popcount

    /* The rodata constants are placed after the .size directive so that
       the size expression only spans the .text section. */
    .section .rodata
    .align  8
.Lm1:   .quad 0x5555555555555555
.Lm2:   .quad 0x3333333333333333
.Lm4:   .quad 0x0F0F0F0F0F0F0F0F
.Lmf:   .quad 0x00000000000000FF
