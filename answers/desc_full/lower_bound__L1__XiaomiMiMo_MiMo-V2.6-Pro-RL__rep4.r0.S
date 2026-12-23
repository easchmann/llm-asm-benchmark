/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx);
 *
 * For every query key k = keys[t]:
 *      idx[t] = min{ i : i == n || sorted[i] >= k }
 *
 * System V AMD64 ABI:
 *      %rdi = n        %rsi = sorted    %rdx = q
 *      %rcx = keys     %r8  = idx
 *
 * Algorithm: one binary search per query key, implemented branch-free
 * (two conditional moves per iteration) so that there is no data dependent
 * branch to mispredict.  Values are "long", hence comparisons are signed.
 *
 * Register allocation (query loop):
 *      %r12            n                     (callee-saved, saved/restored)
 *      %rdx            number of queries left
 *      %rcx, %r8       advancing keys / idx pointers
 *      %r9             current key
 *      %rax = lo , %r10 = hi
 *                      invariant: 0 <= lo <= hi <= n and the answer lies in
 *                      [lo, hi]; initialised with lo = 0, hi = n each query
 *      %rdi, %r11      scratch
 *
 * The search terminates with lo == hi == idx[t].
 * No function is called, no memory other than the three arrays is touched.
 */
        .text
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        .cfi_startproc
        pushq   %r12
        .cfi_def_cfa_offset 16
        .cfi_offset %r12, -16
        movq    %rdi, %r12              /* r12 = n (kept for all queries) */

        testq   %rdx, %rdx              /* q >= 1 per contract, but be safe */
        jz      .Lexit

        .p2align 4
.Lquery:
        movq    (%rcx), %r9             /* key = keys[t]            */
        xorl    %eax, %eax              /* lo = 0                   */
        movq    %r12, %r10              /* hi = n                   */

        /* while (lo < hi) - checked before the first iteration too,
           so that n == 0 would also be handled without reading sorted[0] */
        cmpq    %rax, %r10              /* hi - lo                  */
        jle     .Lstore

        .p2align 4
.Lsearch:
        leaq    (%rax,%r10), %rdi       /* lo + hi                  */
        shrq    %rdi                    /* mid = (lo + hi) / 2      */
                                        /* (logical shift: safe for
                                           n up to 2^63 - 1)        */
        movq    (%rsi,%rdi,8), %r11     /* v = sorted[mid]          */
        cmpq    %r9, %r11               /* flags = v - key          */
        leaq    1(%rdi), %r11           /* mid + 1 (leaves flags)   */
        cmovlq  %r11, %rax              /* if (v  < key) lo = mid+1 */
        cmovgeq %rdi, %r10              /* if (v >= key) hi = mid   */
        cmpq    %rax, %r10              /* hi - lo                  */
        jg      .Lsearch

.Lstore:
        movq    %rax, (%r8)             /* idx[t] = lo = answer     */
        addq    $8, %rcx                /* ++keys                   */
        addq    $8, %r8                 /* ++idx                    */
        decq    %rdx                    /* --q                      */
        jnz     .Lquery

.Lexit:
        popq    %r12
        .cfi_def_cfa_offset 8
        ret
        .cfi_endproc
        .size   lower_bound, .-lower_bound

        .section        .note.GNU-stack,"",@progbits
