/*
 * prefix_sum(long n, const long *a, long *out)
 *
 *   %rdi = n      (>= 1 in practice; n <= 0 returns immediately)
 *   %rsi = a      (input array, n 64-bit signed elements)
 *   %rdx = out    (output array, n 64-bit signed elements, disjoint from a)
 *
 * out[i] = a[0] + a[1] + ... + a[i]   (wrapping two's-complement arithmetic)
 *
 * Implementation notes:
 *  - The scan has an inherent serial dependency (each sum depends on the
 *    previous one), so a straightforward running-sum register is used.  The
 *    loop is unrolled by 4 so that the loop-overhead instructions disappear
 *    behind the 1-cycle add chain and the stores; the routine is memory
 *    bandwidth bound for realistic sizes.
 *  - Up to 3 leading elements (n mod 4) are handled first, so that the main
 *    loop always runs on 4-element groups; element order is preserved.
 *  - Only caller-saved registers (%rax, %rcx, %rdx, %rsi, %rdi, %r8) are
 *    used, no callee-saved registers are clobbered and no calls are made.
 */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
        .p2align 4
prefix_sum:
        testq   %rdi, %rdi              /* n <= 0 -> nothing to do        */
        jle     .Ldone

        xorq    %rax, %rax              /* running sum = 0                */
        movq    %rdi, %rcx              /* rcx = n (kept intact)          */

        movq    %rcx, %r8
        andq    $3, %r8                 /* r8 = n & 3 (leading elements)  */
        je      .Lbody

        /* ---- first (n mod 4) elements, one at a time ---- */
        .p2align 4
.Llead:
        addq    (%rsi), %rax            /* sum += *a                      */
        movq    %rax, (%rdx)            /* *out = sum                     */
        addq    $8, %rsi
        addq    $8, %rdx
        subq    $1, %r8
        jne     .Llead

        /* ---- main loop: 4 elements per iteration ---- */
.Lbody:
        shrq    $2, %rcx                /* rcx = number of 4-element groups */
        je      .Ldone

        .p2align 4
.Lloop:
        addq    (%rsi), %rax
        movq    %rax, (%rdx)
        addq    8(%rsi), %rax
        movq    %rax, 8(%rdx)
        addq    16(%rsi), %rax
        movq    %rax, 16(%rdx)
        addq    24(%rsi), %rax
        movq    %rax, 24(%rdx)
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $1, %rcx
        jne     .Lloop

.Ldone:
        ret
        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
