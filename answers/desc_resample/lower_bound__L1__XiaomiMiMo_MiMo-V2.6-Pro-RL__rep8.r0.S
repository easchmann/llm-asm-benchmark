/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx);
 *
 * x86-64 System V, GNU assembler (AT&T syntax).
 *
 * For every query key we run a completely branch-free binary search:
 *
 *     lo = 0, hi = n
 *     while (lo < hi) {
 *         mid = lo + ((hi - lo) >> 1);
 *         if (sorted[mid] >= key) hi = mid; else lo = mid + 1;
 *     }
 *     idx[t] = lo;
 *
 * Search steps are fare less dependent on branches but heavily dependent on
 * the load of sorted[mid]; therefore four independent searches (four queries)
 * are interleaved inside one loop so that up to 4 independent cache-line
 * accesses are in flight at the same time.  Each interleaved group runs until
 * all of its four searches have converged (the optional iterations of an
 * already converged search are guaranteed to be no-ops, see below), and the
 * remaining 0..3 queries are finished by a single search loop.
 *
 * The index actually loaded is clamped to n-1; this only matters for an
 * already converged search whose answer is n (that is: key is larger than all
 * elements), because an active search always satisfies mid <= hi-1 <= n-1.
 * In that situation sorted[n-1] < key holds forcedly and the update sets
 * lo = (n-1) + 1 = n, hi = n: the state stays unchanged.  All other converged
 * searches use mid = lo = hi = answer < n, where sorted[answer] >= key, so the
 * update sets hi = mid = answer and leaves lo alone: also unchanged.
 *
 * Registers:
 *   rbx = sorted, rbp = n-1, r12 = keys, r13 = idx, r14 = queries left
 *   rax, rcx = temporaries
 *   (lo0,hi0) = rdx,rsi ; (lo1,hi1) = rdi,r8 ;
 *   (lo2,hi2) = r9,r10  ; (lo3,hi3) = r11,r15
 */

        .text
        .globl  lower_bound
        .type   lower_bound, @function

/* STEP lo, hi, keyoff : one binary search step for one query.
 *   \lo     register holding the current answer lower bound
 *   \hi     register holding the current answer upper bound
 *   keyoff  byte offset of this query's key, relative to r12
 * Needs: rbx = sorted, rbp = n-1.  Clobbers rax, rcx.  Flags are clobbered. */
        .macro  STEP lo, hi, keyoff
        movq    \hi, %rax               /* rax  = hi              */
        subq    \lo, %rax               /* rax  = hi - lo         */
        shrq    %rax                    /* rax  = (hi - lo) / 2   */
        leaq    (\lo, %rax), %rax       /* rax  = mid             */
        cmpq    %rbp, %rax              /* mid ? (n-1)            */
        cmovgq  %rbp, %rax              /* mid = min(mid, n-1)    */
        movq    (%rbx,%rax,8), %rcx     /* rcx  = sorted[mid]     */
        cmpq    \keyoff(%r12), %rcx     /* flags: sorted[mid] - key */
        leaq    1(%rax), %rcx           /* rcx  = mid + 1         */
        cmovlq  %rcx, \lo               /* if (val <  key) lo = mid+1 */
        cmovgeq %rax, \hi               /* if (val >= key) hi = mid   */
        .endm

lower_bound:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rsi, %rbx              /* rbx = sorted */
        leaq    -1(%rdi), %rbp          /* rbp = n - 1  */
        movq    %rcx, %r12              /* r12 = keys   */
        movq    %r8,  %r13              /* r13 = idx    */
        movq    %rdx, %r14              /* r14 = number of remaining queries */

        cmpq    $4, %r14
        jb      .Ltail_head

/* ---- four queries at a time ------------------------------------------- */
.Lblock:
        xorl    %edx, %edx              /* lo0 = 0 */
        xorl    %edi, %edi              /* lo1 = 0 */
        xorl    %r9d, %r9d              /* lo2 = 0 */
        xorl    %r11d, %r11d            /* lo3 = 0 */
        leaq    1(%rbp), %rsi           /* hi0 = n */
        leaq    1(%rbp), %r8            /* hi1 = n */
        leaq    1(%rbp), %r10           /* hi2 = n */
        leaq    1(%rbp), %r15           /* hi3 = n */

        .p2align 4
.Lblock_search:
        STEP    %rdx, %rsi, 0           /* query t + 0 */
        STEP    %rdi, %r8,  8           /* query t + 1 */
        STEP    %r9,  %r10, 16          /* query t + 2 */
        STEP    %r11, %r15, 24          /* query t + 3 */

        /* loop while at least one of the four searches is not converged */
        movq    %rsi, %rax
        subq    %rdx, %rax
        movq    %r8,  %rcx
        subq    %rdi, %rcx
        orq     %rcx, %rax
        movq    %r10, %rcx
        subq    %r9,  %rcx
        orq     %rcx, %rax
        movq    %r15, %rcx
        subq    %r11, %rcx
        orq     %rcx, %rax
        jne     .Lblock_search

        movq    %rdx, (%r13)            /* idx[t+0] = lo0 */
        movq    %rdi, 8(%r13)           /* idx[t+1] = lo1 */
        movq    %r9,  16(%r13)          /* idx[t+2] = lo2 */
        movq    %r11, 24(%r13)          /* idx[t+3] = lo3 */

        addq    $32, %r12
        addq    $32, %r13
        subq    $4, %r14
        cmpq    $4, %r14
        jae     .Lblock

/* ---- remaining 0..3 queries, one at a time ----------------------------- */
.Ltail_head:
        testq   %r14, %r14
        jz      .Ldone

.Ltail:
        xorl    %edx, %edx              /* lo = 0 */
        leaq    1(%rbp), %rsi           /* hi = n */

        .p2align 4
.Ltail_search:
        STEP    %rdx, %rsi, 0
        cmpq    %rdx, %rsi              /* while (hi > lo) */
        ja      .Ltail_search

        movq    %rdx, (%r13)            /* *idx++ = lo */
        addq    $8, %r12
        addq    $8, %r13
        decq    %r14
        jne     .Ltail

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   lower_bound, .-lower_bound
        .section .note.GNU-stack,"",@progbits
