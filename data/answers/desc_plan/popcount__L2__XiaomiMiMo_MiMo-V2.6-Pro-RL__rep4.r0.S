/*
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * counts[i] = popcount(a[i])   (number of set bits among bits 0..63), 0 <= i < n
 *
 * x86-64, System V AMD64 ABI, GNU assembler, AT&T syntax.
 *
 * Strategy:
 *   - Vector loop: 4 elements (32 bytes) per iteration, AVX2.
 *       per-byte popcount via nibble LUT (vpshufb), then vpsadbw reduces the
 *       8 bytes of each 64-bit lane to the lane's count (0..64), which is stored
 *       directly as four 64-bit longs.
 *   - Scalar tail: the remaining n & 3 elements, SWAR popcount (no POPCNT ix).
 *
 * No callee-saved registers are used, so there is no frame and no save/restore.
 */

        .text
        .globl  popcount
        .type   popcount, @function
        .p2align 4
popcount:
        /* rcx = k = n >>> 2  (full 4-element blocks), rax = t = n & 3 (tail) */
        movq    %rdi, %rcx
        movq    %rdi, %rax
        shrq    $2, %rcx
        andl    $3, %eax

        /* one-time constants (rdi n is no longer needed after this) */
        vmovdqa .Llut(%rip), %ymm3      /* nibble popcount LUT, both 128-bit lanes */
        movl    $0x0F0F0F0F, %edi
        vmovd   %edi, %xmm4
        vpbroadcastd %xmm4, %ymm4       /* 32 bytes of 0x0F */
        vpxor   %ymm5, %ymm5, %ymm5     /* zero */

        testq   %rcx, %rcx
        je      .Lscalar_setup

        .p2align 4
.Lvector:
        vmovdqu (%rsi), %ymm0           /* 4 x uint64 input */
        vpand   %ymm4, %ymm0, %ymm1     /* low nibble of every byte */
        vpsrlw  $4, %ymm0, %ymm2        /* top nibble of each byte slides into low nibble */
        vpand   %ymm4, %ymm2, %ymm2     /* high nibble of every byte (stray bits removed) */
        vpshufb %ymm1, %ymm3, %ymm1     /* popcount of low nibbles  (bytes 0..8) */
        vpshufb %ymm2, %ymm3, %ymm2     /* popcount of high nibbles (bytes 0..8) */
        vpaddb  %ymm2, %ymm1, %ymm1     /* byte popcounts, 0..8, cannot overflow a byte */
        vpsadbw %ymm5, %ymm1, %ymm0     /* sum of the 8 bytes in each 64-bit lane, 0..64 */
        vmovdqu %ymm0, (%rdx)           /* store 4 x long */

        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rcx
        jne     .Lvector

.Lscalar_setup:
        /* SWAR constants; rcx / rdi are free now */
        movabs  $0x5555555555555555, %r10
        movabs  $0x3333333333333333, %r11
        movabs  $0x0F0F0F0F0F0F0F0F, %rdi
        movabs  $0x0101010101010101, %rcx

        testq   %rax, %rax
        je      .Ldone

        .p2align 4
.Lscalar:
        movq    (%rsi), %r8             /* v = a[i] */
        movq    %r8, %r9
        shrq    $1, %r9
        andq    %r10, %r9
        subq    %r9, %r8                /* 2-bit fields */
        movq    %r8, %r9
        shrq    $2, %r9
        andq    %r11, %r9
        andq    %r11, %r8
        addq    %r9, %r8                /* 4-bit fields */
        movq    %r8, %r9
        shrq    $4, %r9
        addq    %r8, %r9
        andq    %rdi, %r9               /* byte fields */
        imulq   %rcx, %r9               /* sum all bytes */
        shrq    $56, %r9                /* counts[i] in 0..64 */
        movq    %r9, (%rdx)

        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rax
        jne     .Lscalar

.Ldone:
        vzeroupper
        ret
        .size   popcount, .-popcount

        .section .rodata
        .balign 32
.Llut:  /* popcount(nibble) for nibbles 0..15, duplicated for the two AVX2 lanes */
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

        .section .note.GNU-stack,"",@progbits
