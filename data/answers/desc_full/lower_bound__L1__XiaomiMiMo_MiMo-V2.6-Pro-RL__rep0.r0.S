/*
 * lower_bound.S
 *
 * void lower_bound(long n, const long *sorted,
 *                  long q, const long *keys, long *idx);
 *
 * System V AMD64 ABI:  %rdi = n, %rsi = sorted, %rdx = q,
 *                      %rcx = keys, %r8 = idx.
 *
 * For every query t in [0, q):
 *
 *      idx[t] = min { i | 0 <= i <= n && (i == n || sorted[i] >= keys[t]) }
 *
 * `sorted` is non-decreasing, so each query is a lower_bound on a sorted
 * array.  `keys` is not sorted, hence the queries cannot be merged; each
 * query is answered with an independent binary search over `sorted`.
 *
 * The data dependent part of the binary search (the update of the interval
 * [lo, hi)) is done with predicated moves (cmov), so the only branch inside
 * the search is the loop back edge, which is perfectly predictable.  The
 * mid point is computed as lo + ((hi - lo) >> 1) to avoid any overflow.
 *
 * The code is correct for n == 0 and q == 0 as well (both are outside the
 * stated pre-conditions, but are handled for free).
 */

        .text
        .p2align 4
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        push    %r12

        /* r12 = keys + q*8 : one past the last key = end of the query loop */
        lea     (%rcx,%rdx,8), %r12

        cmp     %r12, %rcx
        jae     .Ldone                 /* q == 0: nothing to do */

        /*
         * %rdi  = n                             (invariant)
         * %rsi  = sorted                        (invariant)
         * %rcx  = &keys[t],  advances by 8
         * %r8   = &idx[t],   advances by 8
         * %r12  = one past the last key
         * %r9   = key of the current query
         * %r10  = lo, %r11 = hi, %rax = mid, %rdx = scratch
         */
.Lnext_query:
        mov     (%rcx), %r9            /* key = keys[t]                      */
        add     $8, %rcx

        xor     %r10d, %r10d           /* lo = 0                             */
        mov     %rdi, %r11             /* hi = n                             */

        cmp     %r11, %r10
        jae     .Lstore                /* n == 0 -> answer is 0 (== lo == hi) */

        .p2align 4
.Lsearch:
        /* mid = lo + ((hi - lo) >> 1) : never overflows, works for any n     */
        mov     %r11, %rax
        sub     %r10, %rax
        shr     %rax
        lea     (%r10,%rax), %rax      /* rax = mid                           */

        /* flags = sorted[mid] - key   (signed 64-bit comparison)            */
        cmpq    %r9, (%rsi,%rax,8)
        lea     1(%rax), %rdx          /* rdx = mid + 1                       */
        cmovge  %rax, %r11             /* sorted[mid] >= key -> hi = mid      */
        cmovl   %rdx, %r10             /* sorted[mid] <  key -> lo = mid + 1  */

        cmp     %r11, %r10             /* while (lo < hi)                     */
        jb      .Lsearch

.Lstore:
        mov     %r10, (%r8)            /* idx[t] = lo == hi (the answer)      */
        add     $8, %r8

        cmp     %r12, %rcx
        jb      .Lnext_query

.Ldone:
        pop     %r12
        ret

        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
