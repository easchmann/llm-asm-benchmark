/* lower_bound: for each key, find first index lo in [0, n] such that
 * sorted[lo] >= key (sorted is non-decreasing, signed longs).
 *
 * System V ABI:
 *   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 * Only caller-saved registers are used.
 */
    .text
    .globl  lower_bound
    .type   lower_bound, @function
lower_bound:
    testq   %rdx, %rdx          /* q == 0? (guaranteed >= 1, but safe) */
    je      .Ldone

.Lkey_loop:
    movq    (%rcx), %r10        /* r10 = key = keys[t]                  */
    xorl    %r11d, %r11d        /* r11 = lo = 0                         */
    movq    %rdi, %rax          /* rax = hi = n                         */

.Lsearch_loop:
    cmpq    %rax, %r11          /* while (lo < hi) ...                  */
    jge     .Lstore
    movq    %rax, %r9
    subq    %r11, %r9           /* r9   = hi - lo          (>= 0)       */
    shrq    $1, %r9             /* r9   = (hi - lo) / 2                 */
    addq    %r11, %r9           /* r9   = mid = lo + (hi - lo) / 2      */
    cmpq    %r10, (%rsi,%r9,8)  /* compare sorted[mid] with key         */
    jge     .Lmove_hi           /* sorted[mid] >= key  -> hi = mid      */
    leaq    1(%r9), %r11        /* sorted[mid] <  key  -> lo = mid + 1  */
    jmp     .Lsearch_loop
.Lmove_hi:
    movq    %r9, %rax           /* hi = mid                             */
    jmp     .Lsearch_loop

.Lstore:
    movq    %r11, (%r8)         /* idx[t] = lo                          */
    addq    $8, %rcx            /* advance keys pointer                 */
    addq    $8, %r8             /* advance idx pointer                  */
    subq    $1, %rdx            /* --q                                  */
    jne     .Lkey_loop

.Ldone:
    ret
    .size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
