/*
 * double dot(long n, const double *x, const double *y);
 *
 * System V AMD64 ABI:
 *   %rdi = n, %rsi = x, %rdx = y, result returned in %xmm0
 *
 * Implements the loop
 *   s = 0.0;  for (i = 0; i < n; i++) s += x[i] * y[i];
 * strictly left-to-right, so the result is bit-for-bit identical to the
 * naive reference implementation (no reassociation, no FMA contraction).
 *
 * The 4x unrolled block loop only overlaps the *independent* loads and
 * multiplications; the additions are still performed in increasing index
 * order into the single accumulator, which preserves the exact IEEE-754
 * rounding sequence of the sequential loop.
 *
 * Uses only SSE2 (movsd/mulsd/addsd/xorpd), available on every x86-64 CPU.
 */

        .text
        .p2align 4
        .globl  dot
        .type   dot, @function
dot:
        xorpd   %xmm0, %xmm0            /* s = 0.0                    */
        movq    %rdi, %rcx              /* rcx = elements remaining   */

        .p2align 4
.Lblock:
        cmpq    $4, %rcx
        jb      .Ltail                  /* fewer than 4 elements left */

        /* independent load + multiply pairs (values: x[i]*y[i]) */
        movsd    (%rsi),      %xmm1
        mulsd    (%rdx),      %xmm1
        movsd    8(%rsi),     %xmm2
        mulsd    8(%rdx),     %xmm2
        movsd   16(%rsi),     %xmm3
        mulsd   16(%rdx),     %xmm3
        movsd   24(%rsi),     %xmm4
        mulsd   24(%rdx),     %xmm4

        /* accumulate strictly in index order -> exact sequential result */
        addsd   %xmm1, %xmm0
        addsd   %xmm2, %xmm0
        addsd   %xmm3, %xmm0
        addsd   %xmm4, %xmm0

        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rcx
        jmp     .Lblock

        .p2align 4
.Ltail:
        testq   %rcx, %rcx
        jz      .Ldone

.Ltail_loop:
        movsd   (%rsi), %xmm1
        mulsd   (%rdx), %xmm1
        addsd   %xmm1, %xmm0
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rcx
        jnz     .Ltail_loop

.Ldone:
        ret
        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
