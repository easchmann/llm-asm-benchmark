/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx);
 *
 * For every t in [0,q):
 *     idx[t] = min { i in [0,n] : i = n || sorted[i] >= keys[t] }
 *
 * System V AMD64 arguments:
 *     %rdi = n        ( >= 1 )
 *     %rsi = sorted   ( n longs, non-decreasing, may repeat )
 *     %rdx = q        ( >= 1 )
 *     %rcx = keys     ( q longs )
 *     %r8  = idx      ( q longs, output )
 *
 * The search is the classic branchless binary search: the interval
 * [base, base+len) (with the implicit right end point base+len being
 * still a candidate) is halved every iteration and the update selects
 * between the two results with cmov.  Invariants held at the top of the
 * loop:  1 <= len,  base+len <= n,  hence the mid point base+(len>>1)
 * always addresses a valid element of sorted[].
 *
 * Only caller-saved registers are used (no calls, no stack frame).
 * No SSE/AVX instructions are required.
 */

        .text
        .p2align 4
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        testq   %rdx, %rdx              /* empty query list (defensive) */
        jle     .Ldone

        .p2align 4
.Lnext_key:
        movq    (%rcx), %rax            /* key            */
        movq    %rsi, %r9               /* ptr = &sorted[base], base = 0 */
        movq    %rdi, %r10              /* len = n        */

        .p2align 4
.Lsearch:
        movq    %r10, %r11
        shrq    $1, %r11                /* half      = len >> 1             */
        subq    %r11, %r10
        decq    %r10                    /* len_lt    = len - half - 1       */
        leaq    8(%r9,%r11,8), %r14     /* &sorted[base + half + 1]         */
        cmpq    %rax, (%r9,%r11,8)      /* sorted[base+half]  -  key        */
        cmovl   %r14, %r9               /* if (val < key) ptr  = mid + 1    */
        cmovge  %r11, %r10              /* else         len  = half         */
        testq   %r10, %r10              /*   (lc: len  = len_lt)            */
        jne     .Lsearch

        subq    %rsi, %r9               /* turn the resulting pointer back  */
        shrq    $3, %r9                 /*   into the index base            */
        movq    %r9, (%r8)              /* idx[t] = base                    */

        addq    $8, %rcx                /* next key   */
        addq    $8, %r8
        decq    %rdx
        jne     .Lnext_key

.Ldone:
        ret

        .size   lower_bound, .-lower_bound

        .section        .note.GNU-stack,"",@progbits
