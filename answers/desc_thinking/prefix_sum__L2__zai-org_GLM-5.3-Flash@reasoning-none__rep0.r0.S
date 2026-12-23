/*
 * void prefix_sum(long n, const long *a, long *out)
 *
 * Computes the inclusive prefix sum:
 *     out[i] = a[0] + a[1] + ... + a[i]   for 0 <= i < n
 *
 * System V AMD64 calling convention:
 *     %rdi = n   (>= 1)
 *     %rsi = a   (const long *)
 *     %rdx = out (long *)
 *
 * Uses only scalar integer instructions (SSE2/AVX not required).
 * The prefix sum is inherently serial, so a running accumulator is used.
 * The main loop is unrolled 4 elements at a time; a short tail loop
 * handles the remaining 0..3 elements.
 */
        .text
        .globl  prefix_sum
        .type   prefix_sum, @function

prefix_sum:
        /* %rcx = number of elements remaining */
        movq    %rdi, %rcx
        /* %r9 = running prefix sum, starts at 0 */
        xorl    %r9d, %r9d

        /* If fewer than 4 elements, go straight to the tail loop */
        cmpq    $4, %rcx
        jb      .Ltail

        .p2align 4
.Lloop4:
        addq    0(%rsi), %r9            /* running += a[i+0] */
        movq    %r9, 0(%rdx)            /* out[i+0] = running */
        addq    8(%rsi), %r9
        movq    %r9, 8(%rdx)
        addq    16(%rsi), %r9
        movq    %r9, 16(%rdx)
        addq    24(%rsi), %r9
        movq    %r9, 24(%rdx)
        addq    $32, %rsi               /* advance a by 4 elements */
        addq    $32, %rdx               /* advance out by 4 elements */
        subq    $4, %rcx
        cmpq    $4, %rcx
        jae     .Lloop4                 /* continue while >= 4 remain */

.Ltail:
        jrcxz   .Ldone                  /* rcx == 0 -> nothing left */
.Ltail_loop:
        addq    (%rsi), %r9             /* running += *a */
        movq    %r9, (%rdx)             /* *out = running */
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rcx
        jne     .Ltail_loop
.Ldone:
        ret

        .size   prefix_sum, .-prefix_sum
        .section .note.GNU-stack,"",@progbits
