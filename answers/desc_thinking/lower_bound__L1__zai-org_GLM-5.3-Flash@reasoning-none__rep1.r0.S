/*
 * lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * For each query t in [0, q):
 *     idx[t] = min{ i in [0, n] : i == n  or  sorted[i] >= keys[t] }
 *
 * Per query: classic binary search on the half-open interval [lo, hi).
 * Invariants: every index < lo has sorted[i] < key,
 *             every index >= hi has sorted[i] >= key.
 * When lo == hi, all indices below lo are < key and all from lo on are
 * >= key, so lo is the answer (lo == n covers the "i == n" case).
 *
 * Inner loop is branchless (conditional moves) to avoid mispredicts.
 * mid = lo + (hi - lo) / 2 is used so the sum cannot overflow.
 *
 * System V AMD64 ABI: n=%rdi, sorted=%rsi, q=%rdx, keys=%rcx, idx=%r8.
 */

        .text
        .globl  lower_bound
        .p2align 4
        .type   lower_bound, @function
lower_bound:
        push    %rbx                    /* callee-saved scratch register */
        test    %rdx, %rdx              /* q == 0 -> nothing to do (spec says q >= 1) */
        jle     .Ldone

        /* Persistent: %rdi = n, %rsi = sorted
           Walking:    %rdx = queries remaining, %rcx = keys cursor, %r8 = idx cursor */
.Lnext_query:
        mov     (%rcx), %rax            /* %rax = key = keys[t] */
        xor     %r9d,  %r9d             /* %r9  = lo = 0 */
        mov     %rdi,  %r10             /* %r10 = hi = n, answer in [lo, hi] */

        cmp     %r10,  %r9              /* lo >= hi ? (can only happen if n == 0) */
        jae     .Lstore

.Lsearch:
        mov     %r10,  %r11
        sub     %r9,   %r11             /* %r11 = hi - lo              (> 0 here) */
        shr     $1,    %r11             /* %r11 = (hi - lo) / 2 */
        add     %r9,   %r11             /* %r11 = mid = lo + (hi-lo)/2 */
        lea     1(%r11), %rbx           /* %rbx = mid + 1 */
        cmpq    (%rsi,%r11,8), %rax     /* flags reflect: key - sorted[mid] */
        cmovg   %rbx,  %r9              /* sorted[mid] <  key -> lo = mid + 1 */
        cmovle  %r11,  %r10             /* sorted[mid] >= key -> hi = mid */
        cmp     %r10,  %r9              /* lo - hi */
        jb      .Lsearch                /* keep going while lo < hi */

.Lstore:
        mov     %r9,   (%r8)            /* idx[t] = lo */
        add     $8,    %rcx             /* advance keys cursor */
        add     $8,    %r8              /* advance idx cursor */
        dec     %rdx                    /* one query done */
        jnz     .Lnext_query

.Ldone:
        pop     %rbx
        ret

        .size   lower_bound, .-lower_bound
