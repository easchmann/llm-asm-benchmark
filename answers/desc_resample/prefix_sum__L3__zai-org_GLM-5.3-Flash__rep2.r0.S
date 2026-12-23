/*
 * void prefix_sum(long n, const long *a, long *out)
 *
 * Computes the running (prefix) sum of the array `a` (n elements of
 * 64-bit signed integers) and stores the result in `out`.
 *
 * System V AMD64 calling convention:
 *   %rdi = n          (number of elements, n >= 1)
 *   %rsi = a          (source array, non-overlapping with out)
 *   %rdx = out        (destination array, output only)
 */

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
    .p2align 4
prefix_sum:
    /* Accumulator in %rax (running prefix sum). */
    xor     %rax, %rax

    test    %rdi, %rdi
    je      .Ldone                  /* n >= 1 guaranteed, but be safe */

.Lloop:
    add     (%rsi), %rax            /* running += a[i] */
    mov     %rax, (%rdx)            /* out[i] = running */
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jne     .Lloop

.Ldone:
    ret

    .size   prefix_sum, . - prefix_sum

    .section .note.GNU-stack,"",@progbits
