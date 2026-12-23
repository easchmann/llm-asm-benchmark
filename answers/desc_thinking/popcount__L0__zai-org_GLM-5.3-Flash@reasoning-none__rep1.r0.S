/*
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * For every i in [0, n):  counts[i] = popcount(a[i]).
 *
 * System V x86-64 ABI (GNU as, AT&T syntax):
 *     %rdi = n     %rsi = a     %rdx = counts
 *
 * Strategy: SWAR bit-count (Hacker's Delight), vectorized with AVX2
 * ymm integer ops, 4 uint64 words per iteration; the last (n % 4)
 * elements are handled by the same SWAR sequence on a 64-bit GP
 * register.  No calls, no AVX-512.  All ymm registers are volatile
 * under the System V ABI, so nothing needs to be saved.
 */

        .text
        .globl  popcount
        .type   popcount, @function
        .p2align 5
popcount:
        movq    %rdi, %rcx
        shrq    $2, %rcx                /* rcx = n / 4  (full 4-word vectors) */
        andq    $3, %rdi                /* rdi = n % 4  (scalar tail length) */

        vmovdqa .Lc_ff(%rip), %ymm4     /* final mask   0x00000000000000ff */
        vmovdqa .Lc_m1(%rip), %ymm5     /* popcount K55 0x5555555555555555 */
        vmovdqa .Lc_m2(%rip), %ymm6     /* popcount K33 0x3333333333333333 */
        vmovdqa .Lc_m4(%rip), %ymm7     /* popcount K0f 0x0f0f0f0f0f0f0f0f */

        testq   %rcx, %rcx
        je      .Ltail

        .p2align 4
.Lvloop:
        vmovdqu (%rsi), %ymm0           /* x = a[i .. i+3] (4 x uint64) */

        /* x = x - ((x >> 1) & K55):  each 2-bit field -> pair bit count */
        vpsrlq  $1, %ymm0, %ymm1
        vpand   %ymm5, %ymm1, %ymm1
        vpsubq  %ymm1, %ymm0, %ymm0

        /* x = (x & K33) + ((x >> 2) & K33):  each nibble -> nibble bit count */
        vpsrlq  $2, %ymm0, %ymm1
        vpand   %ymm6, %ymm1, %ymm1
        vpand   %ymm6, %ymm0, %ymm2
        vpaddq  %ymm1, %ymm2, %ymm0

        /* x = (x + (x >> 4)) & K0f:  each byte -> byte bit count (0..8) */
        vpsrlq  $4, %ymm0, %ymm1
        vpaddq  %ymm1, %ymm0, %ymm1
        vpand   %ymm7, %ymm1, %ymm0

        /* Fold the 8 per-byte counts of each 64-bit lane into its byte 0.
         * Every byte sums to at most 64, so no carry ever leaves a byte.
         */
        vpsrlq  $32, %ymm0, %ymm1
        vpaddq  %ymm1, %ymm0, %ymm0     /* add bytes 4 apart */
        vpsrlq  $16, %ymm0, %ymm1
        vpaddq  %ymm1, %ymm0, %ymm0     /* add bytes 2 apart */
        vpsrlq  $8,  %ymm0, %ymm1
        vpaddq  %ymm1, %ymm0, %ymm0     /* add adjacent bytes */
        vpand   %ymm4, %ymm0, %ymm0     /* keep only the total in byte 0 */

        vmovdqu %ymm0, (%rdx)           /* counts[i .. i+3] */

        addq    $32, %rsi
        addq    $32, %rdx
        subq    $1, %rcx
        jne     .Lvloop

.Ltail:
        testq   %rdi, %rdi
        je      .Ldone

        movabsq $0x5555555555555555, %r10
        movabsq $0x3333333333333333, %r11
        movabsq $0x0f0f0f0f0f0f0f0f, %r8
        movabsq $0x0101010101010101, %r9

        .p2align 4
.Lsloop:
        movq    (%rsi), %rax            /* v = a[i] */

        movq    %rax, %rcx
        shrq    $1, %rcx
        andq    %r10, %rcx
        subq    %rcx, %rax              /* x = x - ((x >> 1) & K55) */

        movq    %rax, %rcx
        shrq    $2, %rcx
        andq    %r11, %rcx
        andq    %r11, %rax
        addq    %rcx, %rax              /* x = (x & K33) + ((x >> 2) & K33) */

        movq    %rax, %rcx
        shrq    $4, %rcx
        addq    %rcx, %rax
        andq    %r8, %rax               /* x = (x + (x >> 4)) & K0f */

        imulq   %r9, %rax               /* x * 0x0101010101010101: top byte = total */
        shrq    $56, %rax

        movq    %rax, (%rdx)            /* counts[i] = c */

        addq    $8, %rsi
        addq    $8, %rdx
        subq    $1, %rdi
        jne     .Lsloop

.Ldone:
        vzeroupper
        ret

        .size   popcount, . - popcount

/* ---- constants: one 32-byte lane value each ---- */
        .section .rodata
        .p2align 5
.Lc_m1:
        .quad   0x5555555555555555, 0x5555555555555555
        .quad   0x5555555555555555, 0x5555555555555555
.Lc_m2:
        .quad   0x3333333333333333, 0x3333333333333333
        .quad   0x3333333333333333, 0x3333333333333333
.Lc_m4:
        .quad   0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f
        .quad   0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f
.Lc_ff:
        .quad   0x00000000000000ff, 0x00000000000000ff
        .quad   0x00000000000000ff, 0x00000000000000ff

        .section .note.GNU-stack,"",@progbits
