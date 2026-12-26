/*
 * void prefix_sum(long n, const long *a, long *out);
 *
 * System V AMD64:  n = %rdi, a = %rsi, out = %rdx
 *
 * Computes the inclusive prefix sum:
 *     out[i] = a[0] + a[1] + ... + a[i]      for 0 <= i < n
 *
 * 64-bit arithmetic wraps modulo 2^64 (i.e. signed overflow wraps, as
 * required).  a and out do not overlap (as specified), so this can be
 * done in one forward pass.
 *
 * Only caller-saved registers are used (%rax, %rdx, %rsi, %rdi, %r8),
 * and nothing is saved/restored or written to the stack/red zone.
 * No external calls are made.
 */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
        .align  16
prefix_sum:
        testq   %rdi, %rdi          /* n <= 0 -> nothing to do (spec: n >= 1) */
        jle     .Ldone

        xorl    %eax, %eax          /* running sum = 0 (also zeroes upper half) */
        movq    %rdi, %r8           /* trip counter = n */

        cmpq    $2, %r8             /* fewer than 2 elements? go to tail */
        jl      .Ltail

        .align  16
.Lloop2:                            /* process 2 elements per iteration */
        addq    (%rsi), %rax        /* rax += a[j]                      */
        movq    %rax, (%rdx)        /* out[j]  = rax                    */
        addq    8(%rsi), %rax       /* rax += a[j+1]                    */
        movq    %rax, 8(%rdx)       /* out[j+1] = rax                   */
        addq    $16, %rsi           /* a   += 2                         */
        addq    $16, %rdx           /* out += 2                         */
        subq    $2, %r8             /* n   -= 2                         */
        cmpq    $2, %r8
        jge     .Lloop2

.Ltail:
        testq   %r8, %r8            /* leftover element (odd n)? */
        jz      .Ldone
        addq    (%rsi), %rax
        movq    %rax, (%rdx)

.Ldone:
        ret

        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
