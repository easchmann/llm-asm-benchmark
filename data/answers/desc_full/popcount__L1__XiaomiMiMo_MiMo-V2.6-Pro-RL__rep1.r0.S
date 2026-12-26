/*
 * void popcount(long n, const unsigned long *a, long *counts);
 *
 * System V AMD64 calling convention:
 *     %rdi = n , %rsi = a , %rdx = counts
 *
 * Algorithm
 * ---------
 * Bulk (AVX2): 4 elements (32 bytes) per iteration.
 *   For every byte b of a 64-bit element the number of set bits is computed
 *   with the classic SWAR scheme
 *       x  = x - ((x >> 1) & 0x55..)
 *       x  = (x & 0x33..) + ((x >> 2) & 0x33..)
 *       x  = (x + (x >> 4)) & 0x0F..            -> byte = popcount(byte)
 *   All of these operations exist in VEX.256 form.  (The per-16-bit-lane
 *   shifts vpsrlw are harmless here: the bits that leak from one byte into
 *   the neighbouring one are always removed by the following mask/bounds.)
 *   Finally vpsadbw sums the 8 byte-popcounts of each 64-bit lane and
 *   zero-extends the sum into a 64-bit result, which is exactly the value
 *   that has to be stored in counts[i].
 *
 * Tail (0..3 elements): the very same scheme evaluated in general purpose
 * registers (no POPCNT dependency, no speculative reads past the array).
 *
 * Registers: only caller-saved registers are used, no stack frame is built.
 */

        .text
        .p2align 4
        .globl  popcount
        .type   popcount, @function

popcount:
        testq   %rdi, %rdi              /* n >= 1 is guaranteed, but be safe */
        jle     .Lend

        movq    %rdi, %r9
        andq    $-4, %r9                /* elements handled by the AVX2 loop */
        xorl    %r8d, %r8d              /* i = 0                            */
        cmpq    %r9, %r8
        jge     .Ltail

        vmovdqu .Lm5555(%rip), %ymm4
        vmovdqu .Lm3333(%rip), %ymm5
        vmovdqu .Lm0F0F(%rip), %ymm6
        vpxor   %ymm3, %ymm3, %ymm3     /* zero operand for vpsadbw          */

        .p2align 4
.Lvloop:
        vmovdqu (%rsi,%r8,8), %ymm0     /* 4 x unsigned long                 */

        vpsrlw  $1, %ymm0, %ymm1
        vpand   %ymm4, %ymm1, %ymm1
        vpsubb  %ymm1, %ymm0, %ymm0     /* x - ((x >> 1) & 0x55..)           */

        vpsrlw  $2, %ymm0, %ymm1
        vpand   %ymm5, %ymm1, %ymm1
        vpand   %ymm5, %ymm0, %ymm2
        vpaddb  %ymm1, %ymm2, %ymm0     /* (x & 0x33..) + ((x >> 2) & 0x33..) */

        vpsrlw  $4, %ymm0, %ymm1
        vpaddb  %ymm1, %ymm0, %ymm0
        vpand   %ymm6, %ymm0, %ymm0     /* each byte = popcount of that byte */

        vpsadbw %ymm3, %ymm0, %ymm0     /* one 64-bit lane = sum of 8 bytes  */
        vmovdqu %ymm0, (%rdx,%r8,8)     /* store 4 results (zero extended)   */

        addq    $4, %r8
        cmpq    %r9, %r8
        jl      .Lvloop

        .p2align 4
.Ltail:
        cmpq    %rdi, %r8
        jge     .Lend

        movq    (%rsi,%r8,8), %rax

        movq    %rax, %r10
        shrq    $1, %r10
        movabsq $0x5555555555555555, %r11
        andq    %r11, %r10
        subq    %r10, %rax              /* x - ((x >> 1) & 0x55..)           */

        movq    %rax, %r10
        shrq    $2, %r10
        movabsq $0x3333333333333333, %r11
        andq    %r11, %r10
        andq    %r11, %rax
        addq    %r10, %rax              /* (x & 0x33..) + ((x >> 2) & 0x33..) */

        movq    %rax, %r10
        shrq    $4, %r10
        addq    %rax, %r10
        movabsq $0x0F0F0F0F0F0F0F0F, %r11
        andq    %r11, %r10              /* bytes hold their own popcounts     */

        movq    %r10, %rax
        shrq    $8, %rax
        addq    %rax, %r10
        movq    %r10, %rax
        shrq    $16, %rax
        addq    %rax, %r10
        movq    %r10, %rax
        shrq    $32, %rax
        addq    %rax, %r10

        andq    $0x7F, %r10
        movq    %r10, (%rdx,%r8,8)      /* counts[i] = popcount(a[i])         */
        incq    %r8
        jmp     .Ltail

.Lend:
        vzeroupper
        ret
        .size   popcount, .-popcount

        .section .rodata
        .p2align 5
.Lm5555:
        .quad   0x5555555555555555, 0x5555555555555555
        .quad   0x5555555555555555, 0x5555555555555555
.Lm3333:
        .quad   0x3333333333333333, 0x3333333333333333
        .quad   0x3333333333333333, 0x3333333333333333
.Lm0F0F:
        .quad   0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F
        .quad   0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F

        .section .note.GNU-stack,"",@progbits
