/*
 * void popcount(long n, const unsigned long *a, long *counts);
 *
 *   counts[i] = popcount64(a[i])   for 0 <= i < n,  n >= 1
 *
 * System V AMD64 ABI:  n = %rdi,  a = %rsi,  counts = %rdx
 *
 * Every element is computed with the textbook branch-free 64-bit SWAR
 * popcount in plain GPRs:
 *
 *   x = x - ((x >> 1) & 0x5555555555555555);      // 2-bit sums
 *   x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333);
 *   x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0F;      // byte sums
 *   x = x * 0x0101010101010101;
 *   counts[i] = x >> 56;
 *
 * Properties:
 *   - no vector state, no lookup table, no AVX-anything;
 *   - every memory reference is a single 8-byte element access inside
 *     a[0..n-1] resp. counts[0..n-1] (counts is written exactly once per
 *     element, so nothing is written past counts[n-1]);
 *   - a[] is only read and counts[] only written, arrays never overlap;
 *   - n is a runtime argument and used as the loop trip count;
 *   - only caller-saved registers are used: no prologue/epilogue, no
 *     stack frame, %rsp untouched, nothing is called;
 *   - `imul` is used with a register operand so that %rdx (counts)
 *     is not clobbered by `mul`.
 *
 * This replaces the earlier nibble-LUT / vpshufb / vpsadbw SIMD body, which
 * produced wrong results, while keeping the exact scalar operation sequence
 * that already computed correct values.
 */

        .text
        .globl  popcount
        .type   popcount, @function
popcount:
        /* constants (64-bit immediates must be materialised in registers) */
        movabsq $0x5555555555555555, %r8
        movabsq $0x3333333333333333, %r9
        movabsq $0x0F0F0F0F0F0F0F0F, %r10
        movabsq $0x0101010101010101, %r11

        testq   %rdi, %rdi
        jle     .Ldone              /* contract says n >= 1; guard is free  */

        .p2align 4
.Lloop:
        movq    (%rsi), %rax        /* x = a[i]                            */
        movq    %rax, %rcx
        shrq    $1, %rcx
        andq    %r8, %rcx
        subq    %rcx, %rax          /* x -= (x >> 1) & 0x55..   2-bit sums */
        movq    %rax, %rcx
        shrq    $2, %rcx
        andq    %r9, %rcx
        andq    %r9, %rax
        addq    %rcx, %rax          /* 4-bit (nibble) sums                 */
        movq    %rax, %rcx
        shrq    $4, %rcx
        addq    %rcx, %rax
        andq    %r10, %rax          /* byte sums, each 0..8                */
        imulq   %r11, %rax          /* place the grand total in bits 63:56 */
        shrq    $56, %rax
        movq    %rax, (%rdx)        /* counts[i] = popcount(a[i])          */
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jnz     .Lloop

.Ldone:
        ret
        .size   popcount, .-popcount

        .section .note.GNU-stack,"",@progbits
