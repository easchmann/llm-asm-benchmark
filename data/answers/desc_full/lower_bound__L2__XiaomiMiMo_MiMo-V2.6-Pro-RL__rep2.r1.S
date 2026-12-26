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
 * Classic branchless binary search: the candidate interval
 * [base, base+len] (base itself always being a valid lower bound, and
 * base+len <= n) is halved every iteration; the two possible updates are
 * computed unconditionally and selected with cmov.
 *
 * Invariant at loop entry:  1 <= len,  base+len <= n,  so mid = base+(len>>1)
 * always indexes a valid element of sorted[].
 *
 * Registers used: %rax (key), %r9 (ptr = &sorted[base]), %r10 (len),
 * %r11 (scratch: half / &sorted[base+half+1]).
 *
 * Only caller-saved registers are touched (no calls, no stack, no frame),
 * so all callee-saved registers are preserved automatically.
 */

        .text
        .p2align 4
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        testq   %rdx, %rdx              /* defensive: empty query list */
        jle     .Ldone

        .p2align 4
.Lnext_key:
        movq    (%rcx), %rax            /* key                     */
        movq    %rsi, %r9               /* ptr  = &sorted[0]       */
        movq    %rdi, %r10              /* len  = n                */

        .p2align 4
.Lsearch:
        movq    %r10, %r11
        shrq    $1, %r11                /* half      = len >> 1              */
        subq    %r11, %r10
        decq    %r10                    /* len_lt    = len - half - 1        */

        cmpq    %rax, (%r9,%r11,8)      /* sorted[base+half]  -  key         */
        cmovge  %r11, %r10              /* if (val >= key) len = half        */
        leaq    8(%r9,%r11,8), %r11     /* &sorted[base+half+1]; LEA keeps   */
                                        /* the flags, so cmp's are still live */
        cmovl   %r11, %r9               /* if (val <  key) ptr = mid + 1     */

        testq   %r10, %r10              /* (len is len_lt in the taken case) */
        jne     .Lsearch

        subq    %rsi, %r9               /* turn the pointer back into        */
        shrq    $3, %r9                 /*   the resulting index base        */
        movq    %r9, (%r8)              /* idx[t] = base                     */

        addq    $8, %rcx                /* next key                          */
        addq    $8, %r8
        decq    %rdx
        jne     .Lnext_key

.Ldone:
        ret

        .size   lower_bound, .-lower_bound

        .section        .note.GNU-stack,"",@progbits
