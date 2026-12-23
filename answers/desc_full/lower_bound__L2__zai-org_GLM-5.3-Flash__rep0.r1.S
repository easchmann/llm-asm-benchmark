/* lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * For each query t in [0, q): " +
 *   idx[t] = min { i in [0, n] : i == n or sorted[i] >= keys[t] }
 *
 * Uses a classic binary search (halving on the upper bound) per query.
 * Register usage (System V AMD64): " +
 *   rdi = n
 *   rsi = sorted
 *   rdx = q (remaining queries)
 *   rcx = keys pointer
 *   r8  = idx pointer
 *   r9  = current key
 *   r10 = lo (inclusive lower bound)
 *   r11 = hi (exclusive upper bound)
 *   rax = mid / scratch
 */

        .text
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        /* if q == 0 nothing to do (q >= 1 per contract, but be safe) */
        test    %rdx, %rdx
        jz      .Ldone

.Lquery_loop:
        movq    (%rcx), %r9             /* key = keys[t] */

        /* binary search invariant: sorted[i] < key for i < lo, " +
           sorted[i] >= key or i == n for i >= hi; answer in [lo, hi] */
        xor     %r10, %r10              /* lo = 0 */
        movq    %rdi, %r11              /* hi = n */

.Lbin_search:
        cmp     %r11, %r10              /* lo >= hi ? */
        jae     .Lfound

        /* mid = (lo + hi) / 2   (lo < hi guarantees lo <= mid < hi) */
        lea     (%r10, %r11), %rax
        shr     $1, %rax

        cmpq    %r9, (%rsi, %rax, 8)    /* compare sorted[mid] with key */
        jge     .Lgo_left
        /* sorted[mid] < key: answer lies strictly right of mid */
        lea     1(%rax), %r10           /* lo = mid + 1 */
        jmp     .Lbin_search
.Lgo_left:
        /* sorted[mid] >= key: mid is a valid answer, keep it as new hi */
        movq    %rax, %r11              /* hi = mid */
        jmp     .Lbin_search

.Lfound:
        movq    %r10, (%r8)             /* idx[t] = lo (== n if not found) */
        add     $8, %rcx                /* next key */
        add     $8, %r8                 /* next output slot */
        dec     %rdx                    /* one fewer query */
        jnz     .Lquery_loop

.Ldone:
        ret
        .size   lower_bound, .-lower_bound
