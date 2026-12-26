/* lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * For each query key, binary-search for the first position in `sorted`
 * whose element is >= key (standard lower bound), storing the result
 * index into idx[t].
 *
 * Register plan (System V ABI):
 *   rdi = n        (kept, also reused as scratch inside inner loop)
 *   rsi = sorted   (base pointer, kept)
 *   rdx = q        (converted to a countdown counter over queries)
 *   rcx = keys     (walking pointer, advanced by 8 per query)
 *   r8  = idx      (walking pointer, advanced by 8 per query)
 *   r9  = n        (saved copy of array length)
 *   r10 = current key
 *   r11 = lo
 *   rax = hi
 *
 * No stack usage, no calls.
 */
    .text
    .globl  lower_bound
    .type   lower_bound, @function
    .p2align 4
lower_bound:
    movq    %rdi, %r9               /* r9 = n */

.Lquery_loop:
    movq    (%rcx), %r10            /* r10 = keys[t] */
    addq    $8, %rcx                /* advance keys pointer */
    xorl    %r11d, %r11d            /* lo = 0 */
    movq    %r9, %rax               /* hi = n */

.Lbinary_search:
    cmpq    %rax, %r11              /* lo - hi */
    jae     .Lsearch_done           /* while (lo < hi) */

    /* mid = lo + (hi - lo) / 2 */
    movq    %rax, %rdi
    subq    %r11, %rdi              /* hi - lo */
    shrq    $1, %rdi                /* / 2 (both non-negative, safe) */
    addq    %r11, %rdi              /* mid */

    /* compare sorted[mid] with key */
    cmpq    %r10, (%rsi,%rdi,8)     /* sorted[mid] - key */
    jge     .Lgo_left_half          /* sorted[mid] >= key -> hi = mid */

    leaq    1(%rdi), %r11           /* sorted[mid] < key -> lo = mid + 1 */
    jmp     .Lbinary_search

.Lgo_left_half:
    movq    %rdi, %rax              /* hi = mid */
    jmp     .Lbinary_search

.Lsearch_done:
    movq    %r11, (%r8)             /* idx[t] = lo */
    addq    $8, %r8                 /* advance idx pointer */
    decq    %rdx                    /* --remaining queries */
    jne     .Lquery_loop

    ret
.Lfunc_end:
    .size   lower_bound, .Lfunc_end - lower_bound

    .section .note.GNU-stack,"",@progbits
