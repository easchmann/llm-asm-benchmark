/*
   sort8(long n, long *a)

   Sorts each block of 8 consecutive longs (64-bit signed integers) in
   place, ascending.  n is a positive multiple of 8.

   AVX2 implementation.  The 8 elements of a block are loaded into two
   YMM registers (each holding four 64-bit lanes):

       ymm0 = a[8g..8g+3],  ymm1 = a[8g+4..8g+7]

   The block is sorted with the standard scheme

       sort the two 4-element halves,
       make the second half descending (bitonic concatenation),
       bitonic merge (half-cleaner + two in-lane merges).

   Since AVX2 has no min/max for 64-bit integers, every comparators is
   implemented as

       permute  ->  vpcmpgtq  ->  vblendvpd

   together with a small constant "direction" mask telling which lane of a
   comparators receives the maximum (vblendvpd selects with lane sign bits).
*/

    .text
    .p2align 4
    .globl sort8
    .type sort8, @function
sort8:
    /* rdi = n, rsi = a */
    testq       %rdi, %rdi
    jle         .Ldone

    leaq        (%rsi,%rdi,8), %r8          /* end = a + n  (in bytes) */

    /* direction masks: sign bit set in the lanes that keep the maximum */
    vmovdqu     .Ld1(%rip), %ymm12          /* lanes 1,3 */
    vmovdqu     .Ld2(%rip), %ymm13          /* lanes 2,3 */
    vmovdqu     .Ld3(%rip), %ymm14          /* lane  2   */

    .p2align 4
.Lloop:
    vmovdqu     (%rsi), %ymm0               /* a[8g+0..3] */
    vmovdqu     32(%rsi), %ymm1             /* a[8g+4..7] */

    /* ---------------------------------------------------------------- */
    /* Sort the two 4-element halves (ascending fine for both, the      */
    /* second one is reversed afterwards).  Network:                    */
    /*     (0,1)(2,3) | (0,2)(1,3) | (1,2)                             */
    /* ---------------------------------------------------------------- */

    /* stage A: compare lanes (0,1) and (2,3), minimum to lanes 0,2     */
    vpermq      $0xB1, %ymm0, %ymm2         /* [y1,y0,y3,y2] */
    vpcmpgtq    %ymm2, %ymm0, %ymm3
    vpxor       %ymm12, %ymm3, %ymm3
    vblendvpd   %ymm3, %ymm2, %ymm0, %ymm0

    vpermq      $0xB1, %ymm1, %ymm2
    vpcmpgtq    %ymm2, %ymm1, %ymm3
    vpxor       %ymm12, %ymm3, %ymm3
    vblendvpd   %ymm3, %ymm2, %ymm1, %ymm1

    /* stage B: compare lanes (0,2) and (1,3), minimum to lanes 0,1     */
    vpermq      $0x4E, %ymm0, %ymm2         /* [y2,y3,y0,y1] */
    vpcmpgtq    %ymm2, %ymm0, %ymm3
    vpxor       %ymm13, %ymm3, %ymm3
    vblendvpd   %ymm3, %ymm2, %ymm0, %ymm0

    vpermq      $0x4E, %ymm1, %ymm2
    vpcmpgtq    %ymm2, %ymm1, %ymm3
    vpxor       %ymm13, %ymm3, %ymm3
    vblendvpd   %ymm3, %ymm2, %ymm1, %ymm1

    /* stage C: compare lanes (1,2), minimum to lane 1                  */
    vpermq      $0xD8, %ymm0, %ymm2         /* [y0,y2,y1,y3] */
    vpcmpgtq    %ymm2, %ymm0, %ymm3
    vpxor       %ymm14, %ymm3, %ymm3
    vblendvpd   %ymm3, %ymm2, %ymm0, %ymm0

    vpermq      $0xD8, %ymm1, %ymm2
    vpcmpgtq    %ymm2, %ymm1, %ymm3
    vpxor       %ymm14, %ymm3, %ymm3
    vblendvpd   %ymm3, %ymm2, %ymm1, %ymm1

    /* ---------------------------------------------------------------- */
    /* Make the second half descending, so                             */
    /* v ++ w is bitonic                                               */
    /* ---------------------------------------------------------------- */
    vpermq      $0x1B, %ymm1, %ymm1         /* reverse the 4 lanes */

    /* ---------------------------------------------------------------- */
    /* Bitonic merge, half-cleaner: compare lane i of ymm0 with lane i   */
    /* of ymm1, minimum to ymm0, maximum to ymm1                        */
    /* ---------------------------------------------------------------- */
    vpcmpgtq    %ymm1, %ymm0, %ymm2          /* m = (ymm0 > ymm1) */
    vmovdqa     %ymm1, %ymm3                 /* keep old ymm1 */
    vblendvpd   %ymm2, %ymm0, %ymm1, %ymm1   /* ymm1 = max */
    vblendvpd   %ymm2, %ymm3, %ymm0, %ymm0   /* ymm0 = min */

    /* ---------------------------------------------------------------- */
    /* 2nd merge stage: compare lanes (0,2) and (1,3), minimum to   */
    /* lanes 0,1 (in both halves)                                       */
    /* ---------------------------------------------------------------- */
    vpermq      $0x4E, %ymm0, %ymm2
    vpcmpgtq    %ymm2, %ymm0, %ymm3
    vpxor       %ymm13, %ymm3, %ymm3
    vblendvpd   %ymm3, %ymm2, %ymm0, %ymm0

    vpermq      $0x4E, %ymm1, %ymm2
    vpcmpgtq    %ymm2, %ymm1, %ymm3
    vpxor       %ymm13, %ymm3, %ymm3
    vblendvpd   %ymm3, %ymm2, %ymm1, %ymm1

    /* ---------------------------------------------------------------- */
    /* 3rd merge stage: compare lanes (0,1) and (2,3), minimum to   */
    /* lanes 0,2 (in both halves)                                       */
    /* ---------------------------------------------------------------- */
    vpermq      $0xB1, %ymm0, %ymm2
    vpcmpgtq    %ymm2, %ymm0, %ymm3
    vpxor       %ymm12, %ymm3, %ymm3
    vblendvpd   %ymm3, %ymm2, %ymm0, %ymm0

    vpermq      $0xB1, %ymm1, %ymm2
    vpcmpgtq    %ymm2, %ymm1, %ymm3
    vpxor       %ymm12, %ymm3, %ymm3
    vblendvpd   %ymm3, %ymm2, %ymm1, %ymm1

    /* ---------------------------------------------------------------- */
    vmovdqu     %ymm0, (%rsi)
    vmovdqu     %ymm1, 32(%rsi)

    addq        $64, %rsi
    cmpq        %r8, %rsi
    jb          .Lloop

.Ldone:
    vzeroupper
    ret
    .size sort8, .-sort8

    /* Direction masks (only the lane sign bits matter for vblendvpd) */
    .section .rodata
    .align 32
.Ld1:                                   /* maximum goes to lanes 1,3 */
    .quad 0x0000000000000000
    .quad 0x8000000000000000
    .quad 0x0000000000000000
    .quad 0x8000000000000000
.Ld2:                                   /* maximum goes to lanes 2,3 */
    .quad 0x0000000000000000
    .quad 0x0000000000000000
    .quad 0x8000000000000000
    .quad 0x8000000000000000
.Ld3:                                   /* maximum goes to lane 2 */
    .quad 0x0000000000000000
    .quad 0x0000000000000000
    .quad 0x8000000000000000
    .quad 0x0000000000000000

    .section .note.GNU-stack,"",@progbits
