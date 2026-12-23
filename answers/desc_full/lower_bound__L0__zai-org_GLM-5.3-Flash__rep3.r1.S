/* void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * System V AMD64 calling convention:
 *   rdi = n
 *   rsi = sorted
 *   rdx = q
 *   rcx = keys
 *   r8  = idx
 *
 * For each query t:
 *   lo = 0, hi = n
 *   while (lo < hi):
 *       mid = lo + (hi - lo) / 2
 *       if (sorted[mid] < keys[t]) lo = mid + 1
 *       else hi = mid
 *   idx[t] = lo
 */

    .text
    .globl  lower_bound
    .type   lower_bound, @function

lower_bound:
    /* Nothing to do if q == 0 (spec says q >= 1, but be robust) */
    testq   %rdx, %rdx
    je      .Ldone

.Louter_loop:
    movq    (%rcx), %r11        /* r11 = keys[t] (current key) */
    movq    %rdi, %rax          /* rax = hi = n */
    xorl    %r9d, %r9d          /* r9  = lo = 0 */

.Linner_loop:
    cmpq    %r9, %rax           /* compare hi with lo */
    jle     .Lstore             /* if (lo >= hi) done with this query */

    /* mid = lo + (hi - lo) / 2 */
    movq    %rax, %r10          /* r10 = hi */
    subq    %r9, %r10           /* r10 = hi - lo */
    shrq    $1, %r10            /* r10 = (hi - lo) / 2  (unsigned, both >= 0) */
    addq    %r9, %r10           /* r10 = mid */

    /* compare key with sorted[mid]:  key - sorted[mid] */
    cmpq    (%rsi,%r10,8), %r11
    jg      .Lleft              /* key > sorted[mid]  => sorted[mid] < key */

.Lshrink_hi:
    movq    %r10, %rax          /* sorted[mid] >= key : hi = mid */
    jmp     .Linner_loop

.Lleft:
    leaq    1(%r10), %r9        /* sorted[mid] < key  : lo = mid + 1 */
    jmp     .Linner_loop

.Lstore:
    movq    %r9, (%r8)          /* idx[t] = lo */
    addq    $8, %r8             /* advance idx pointer */
    addq    $8, %rcx            /* advance keys pointer */
    decq    %rdx                /* t++ */
    jne     .Louter_loop

.Ldone:
    ret

    .size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
