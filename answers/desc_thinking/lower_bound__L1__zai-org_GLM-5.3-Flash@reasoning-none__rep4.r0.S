/*
 * lower_bound(long n, const long *sorted, long q,
 *             const long *keys, long *idx)
 *
 * System V AMD64 (GNU as, AT&T syntax):
 *   %rdi = n          %rsi = sorted      %rdx = q
 *   %rcx = keys       %r8  = idx
 *
 * For every t in [0, q):
 *     idx[t] = min { i in [0, n] : i == n or sorted[i] >= keys[t] }
 *
 * Each query is answered with a data-independent (CMOV-based) binary
 * search, so there is no hard-to-predict data-dependent branch.
 * Invariant maintained at every step:
 *     all of sorted[0 .. lo-1] <  key
 *     all of sorted[hi .. n-1] >= key
 * The search stops when lo == hi; that index is the answer.
 *
 * Uses only caller-saved registers, no stack frame, no calls,
 * no SIMD (SSE2/AVX2 permitted but not needed).
 */

        .text
        .globl  lower_bound
        .type   lower_bound, @function

lower_bound:
        testq   %rdx, %rdx              /* q == 0: nothing to do          */
        je      .Ldone

.Lquery:                                /* ---- one query ---------------- */
        movq    (%rcx), %r10            /* key = *keys;  keys++           */
        addq    $8, %rcx
        xorl    %eax, %eax              /* lo = 0                         */
        movq    %rdi, %r11              /* hi = n                         */

.Lsearch:
        cmpq    %r11, %rax              /* lo - hi                        */
        jae     .Lfound                 /* lo >= hi  ->  lo is the answer */

        leaq    (%rax,%r11), %r9        /* lo + hi                        */
        shrq    $1, %r9                 /* mid = (lo + hi) / 2            */
        cmpq    (%rsi,%r9,8), %r10      /* key - sorted[mid]              */
        cmovle  %r9, %r11               /* key <= sorted[mid]: hi = mid   */
        leaq    1(%r9), %r9             /* mid + 1 (lea keeps flags)      */
        cmovg   %r9, %rax               /* key >  sorted[mid]: lo = mid+1 */
        jmp     .Lsearch

.Lfound:
        movq    %rax, (%r8)             /* *idx++ = lo                    */
        addq    $8, %r8
        decq    %rdx                    /* next query                     */
        jnz     .Lquery

.Ldone:
        ret

        .size   lower_bound, .-lower_bound
