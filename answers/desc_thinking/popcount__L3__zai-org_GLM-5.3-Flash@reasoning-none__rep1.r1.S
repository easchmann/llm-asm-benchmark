/*
 * popcount(long n, const unsigned long *a, long *counts)
 *
 * For i in [0, n): counts[i] = number of set bits in a[i].
 *
 * Strategy:
 *   - Vector main loop: AVX2, 16 elements (4 x YMM) per iteration.
 *     Popcount of each 64-bit lane is computed with the classic SWAR
 *     nibble / byte reduction (all shifts are lane-local VPSRLQ):
 *         x = x - ((x >> 1) & 0x5555555555555555)   2-bit counts
 *         x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
 *         x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0F   byte counts (0..8)
 *     VPSADBW against zero then sums the 8 byte counts of each 64-bit
 *     lane, directly yielding the element popcount (0..64), which is
 *     stored as a 64-bit result with VMOVDQU.
 *   - Tail (n % 16 elements): scalar 64-bit SWAR popcount with the
 *     multiply-by-0x0101010101010101 >> 56 finish.  Note: that constant
 *     must be loaded literally with movabsq; it can NOT be derived by
 *     shifting 0x0f0f... (a qword shift by 4 gives 0x00f0f0f0f0f0f0f0).
 *
 * call-id: 397694
 */

        .text
        .globl  popcount
        .type   popcount, @function
        .p2align 4
popcount:
        /* System V: rdi = n, rsi = a, rdx = counts */

        movq    %rdi, %rcx              /* rcx = n                       */
        andq    $-16, %rcx              /* elements done by vector loop  */
        leaq    (%rsi,%rcx,8), %r8      /* r8 = a + main*8 (loop end)    */

        vmovdqa .Lk55(%rip), %ymm8      /* 0x5555... per 64-bit lane     */
        vmovdqa .Lk33(%rip), %ymm9      /* 0x3333...                     */
        vmovdqa .Lk0f(%rip), %ymm10     /* 0x0f0f...                     */
        vpxor   %ymm11, %ymm11, %ymm11  /* zero                          */

        testq   %rcx, %rcx
        je      .Ltail

        .p2align 4
.Lmain_loop:                            /* 16 elements per iteration */
        vmovdqu  0(%rsi), %ymm0
        vmovdqu 32(%rsi), %ymm1
        vmovdqu 64(%rsi), %ymm2
        vmovdqu 96(%rsi), %ymm3
        addq    $128, %rsi

        /* x = x - ((x >> 1) & M55) : 2-bit field counts */
        vpsrlq $1, %ymm0, %ymm4
        vpsrlq $1, %ymm1, %ymm5
        vpsrlq $1, %ymm2, %ymm6
        vpsrlq $1, %ymm3, %ymm7
        vpand  %ymm8, %ymm4, %ymm4
        vpand  %ymm8, %ymm5, %ymm5
        vpand  %ymm8, %ymm6, %ymm6
        vpand  %ymm8, %ymm7, %ymm7
        vpsubq %ymm4, %ymm0, %ymm0
        vpsubq %ymm5, %ymm1, %ymm1
        vpsubq %ymm6, %ymm2, %ymm2
        vpsubq %ymm7, %ymm3, %ymm3

        /* x = (x & M33) + ((x >> 2) & M33) : nibble counts */
        vpsrlq $2, %ymm0, %ymm4
        vpsrlq $2, %ymm1, %ymm5
        vpsrlq $2, %ymm2, %ymm6
        vpsrlq $2, %ymm3, %ymm7
        vpand  %ymm9, %ymm4, %ymm4
        vpand  %ymm9, %ymm5, %ymm5
        vpand  %ymm9, %ymm6, %ymm6
        vpand  %ymm9, %ymm7, %ymm7
        vpand  %ymm9, %ymm0, %ymm0
        vpand  %ymm9, %ymm1, %ymm1
        vpand  %ymm9, %ymm2, %ymm2
        vpand  %ymm9, %ymm3, %ymm3
        vpaddq %ymm4, %ymm0, %ymm0
        vpaddq %ymm5, %ymm1, %ymm1
        vpaddq %ymm6, %ymm2, %ymm2
        vpaddq %ymm7, %ymm3, %ymm3

        /* x = (x + (x >> 4)) & M0f : byte counts (0..8 per byte) */
        vpsrlq $4, %ymm0, %ymm4
        vpsrlq $4, %ymm1, %ymm5
        vpsrlq $4, %ymm2, %ymm6
        vpsrlq $4, %ymm3, %ymm7
        vpaddq %ymm4, %ymm0, %ymm0
        vpaddq %ymm5, %ymm1, %ymm1
        vpaddq %ymm6, %ymm2, %ymm2
        vpaddq %ymm7, %ymm3, %ymm3
        vpand  %ymm10, %ymm0, %ymm0
        vpand  %ymm10, %ymm1, %ymm1
        vpand  %ymm10, %ymm2, %ymm2
        vpand  %ymm10, %ymm3, %ymm3

        /* horizontal sum of the 8 byte counts per 64-bit lane */
        vpsadbw %ymm11, %ymm0, %ymm0
        vpsadbw %ymm11, %ymm1, %ymm1
        vpsadbw %ymm11, %ymm2, %ymm2
        vpsadbw %ymm11, %ymm3, %ymm3

        vmovdqu %ymm0,  0(%rdx)
        vmovdqu %ymm1, 32(%rdx)
        vmovdqu %ymm2, 64(%rdx)
        vmovdqu %ymm3, 96(%rdx)
        addq    $128, %rdx

        cmpq    %r8, %rsi
        jb      .Lmain_loop

.Ltail:                                 /* remaining n & 15 elements */
        movl    %edi, %ecx              /* n & 15 (low bits suffice)     */
        andl    $15, %ecx
        je      .Ldone

        movabsq $0x5555555555555555, %r9
        movabsq $0x3333333333333333, %r10
        movabsq $0x0f0f0f0f0f0f0f0f, %r11
        movabsq $0x0101010101010101, %r8   /* byte-sum multiplier       */

        .p2align 4
.Ltail_loop:
        movq    (%rsi), %rax            /* x = a[i]                      */

        movq    %rax, %rdi              /* rdi = scratch (rdi now free)  */
        shrq    $1, %rdi
        andq    %r9, %rdi
        subq    %rdi, %rax              /* x -= (x >> 1) & M55           */

        movq    %rax, %rdi
        shrq    $2, %rdi
        andq    %r10, %rdi
        andq    %r10, %rax
        addq    %rdi, %rax              /* (x & M33) + ((x >> 2) & M33)  */

        movq    %rax, %rdi
        shrq    $4, %rdi
        addq    %rdi, %rax
        andq    %r11, %rax              /* byte counts (0..8 each)       */

        imulq   %r8, %rax               /* byte-wise horizontal sum      */
        shrq    $56, %rax               /* total popcount in top byte    */

        movq    %rax, (%rdx)            /* counts[i]                     */
        addq    $8, %rsi
        addq    $8, %rdx
        decl    %ecx
        jnz     .Ltail_loop

.Ldone:
        vzeroupper
        ret
        .size   popcount, .-popcount

        .section .rodata
        .p2align 5
.Lk55:  .quad 0x5555555555555555, 0x5555555555555555, 0x5555555555555555, 0x5555555555555555
.Lk33:  .quad 0x3333333333333333, 0x3333333333333333, 0x3333333333333333, 0x3333333333333333
.Lk0f:  .quad 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f
