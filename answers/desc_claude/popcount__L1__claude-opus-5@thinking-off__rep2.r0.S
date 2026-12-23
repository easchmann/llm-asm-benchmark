/* call-id: 839089 */
/* void popcount(long n, const unsigned long *a, long *counts)
 *
 *   rdi = n
 *   rsi = a       (const unsigned long *)
 *   rdx = counts  (long *)
 *
 * counts[i] = number of 1 bits in a[i], for i = 0 .. n-1
 *
 * Bulk: AVX2 nibble-LUT popcount (Muła's algorithm): split bytes into
 *       nibbles, vpshufb a 16-entry table, add, then vpsadbw against zero
 *       to horizontally sum each group of 8 bytes straight into a 64-bit
 *       lane.  4 x u64 handled per iteration.
 * Tail: scalar SWAR popcount (no POPCNT needed, so SSE2/AVX2 suffice).
 *
 * %rbx is callee-saved, so it is pushed/popped around its use.
 */

        .section .rodata
        .align  32
.Lnibble_table:
        /* popcount of 0..15, duplicated for both 128-bit lanes of vpshufb */
        .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

        .text
        .globl  popcount
        .type   popcount, @function
        .align  16
popcount:
        testq   %rdi, %rdi
        jle     .Lret                           /* n <= 0: nothing to do */

        pushq   %rbx                            /* preserve callee-saved rbx */

        movq    %rdi, %r11                      /* r11 = n */
        xorl    %eax, %eax                      /* rax = i = 0 */

        cmpq    $4, %r11
        jb      .Lscalar                        /* fewer than 4 elements */

/* ------------------------- AVX2 vector path ------------------------- */
        vmovdqa .Lnibble_table(%rip), %ymm3     /* nibble popcount LUT */
        movl    $0x0f0f0f0f, %ecx
        vmovd   %ecx, %xmm4
        vpbroadcastd %xmm4, %ymm4               /* ymm4 = 0x0f in every byte */
        vpxor   %xmm5, %xmm5, %xmm5             /* ymm5 = 0 */

        movq    %r11, %rbx
        andq    $-4, %rbx                       /* rbx = n & ~3 (vector bound) */

        .align  16
.Lloop4:
        vmovdqu (%rsi,%rax,8), %ymm0            /* load 4 x u64 */

        vpand   %ymm4, %ymm0, %ymm1             /* low nibble of each byte */
        vpsrlw  $4, %ymm0, %ymm2
        vpand   %ymm4, %ymm2, %ymm2             /* high nibble of each byte */

        vpshufb %ymm1, %ymm3, %ymm1             /* popcount(low nibbles) */
        vpshufb %ymm2, %ymm3, %ymm2             /* popcount(high nibbles) */

        vpaddb  %ymm2, %ymm1, %ymm1             /* per-byte popcount (<= 8) */
        vpsadbw %ymm5, %ymm1, %ymm1             /* sum per 8 bytes -> 64-bit */

        vmovdqu %ymm1, (%rdx,%rax,8)            /* store 4 x i64 */

        addq    $4, %rax
        cmpq    %rbx, %rax
        jb      .Lloop4

        vzeroupper

/* --------------------------- scalar tail --------------------------- */
.Lscalar:
        cmpq    %r11, %rax
        jae     .Ldone

        movabsq $0x5555555555555555, %r8
        movabsq $0x3333333333333333, %r9
        movabsq $0x0f0f0f0f0f0f0f0f, %r10
        movabsq $0x0101010101010101, %rdi

        .align  16
.Lscalar_loop:
        movq    (%rsi,%rax,8), %rcx             /* rcx = x */

        /* x = x - ((x >> 1) & 0x5555555555555555) */
        movq    %rcx, %rbx
        shrq    $1, %rbx
        andq    %r8, %rbx
        subq    %rbx, %rcx

        /* x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333) */
        movq    %rcx, %rbx
        shrq    $2, %rbx
        andq    %r9, %rbx
        andq    %r9, %rcx
        addq    %rbx, %rcx

        /* x = (x + (x >> 4)) & 0x0f0f0f0f0f0f0f0f */
        movq    %rcx, %rbx
        shrq    $4, %rbx
        addq    %rbx, %rcx
        andq    %r10, %rcx

        /* result = (x * 0x0101010101010101) >> 56 */
        imulq   %rdi, %rcx
        shrq    $56, %rcx

        movq    %rcx, (%rdx,%rax,8)

        incq    %rax
        cmpq    %r11, %rax
        jb      .Lscalar_loop

.Ldone:
        popq    %rbx
.Lret:
        ret
        .size   popcount, .-popcount
