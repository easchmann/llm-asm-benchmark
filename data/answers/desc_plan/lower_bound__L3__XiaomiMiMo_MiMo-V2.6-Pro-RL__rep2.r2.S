/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx);
 *
 * System V AMD64 ABI arguments:
 *   %rdi = n         (%rdi >= 1)
 *   %rsi = sorted    (n quadwords, non-decreasing, duplicates allowed)
 *   %rdx = q         (%rdx >= 1)
 *   %rcx = keys      (q quadwords)
 *   %r8  = idx       (q quadwords, output only)
 *
 * For every key the smallest position p in [0, n] with sorted[p] >= key is
 * written to idx (p = n when no such position exists).
 *
 * Implementation: classic binary search per key, with the invariant
 * "the answer lies in [lo, hi]":
 *      lo = 0, hi = n
 *      while (lo < hi) {
 *          mid = lo + ((hi - lo) >> 1);
 *          if (key > sorted[mid])  lo = mid + 1;
 *          else                    hi = mid;
 *      }
 *      answer = lo;                      /* may be n */
 *
 * The update is done branchless with cmovg/cmovle.  The loop guard lo < hi
 * guarantees 0 <= mid < hi <= n, so sorted[mid] is always in range.  Because
 * the comparison is "key > value" (strict) for the lo update and "key <= value"
 * for the hi update, the *first* position whose value is >= key is returned,
 * which is exactly the lower bound even with repeated values.  All comparisons
 * are signed 64-bit, matching the C type `long`.
 *
 * Only baseline x86-64 instructions are used (no SSE/AVX/AVX2/AVX-512), so the
 * code cannot raise #UD on a CPU or emulator without AVX support.  Callee-saved
 * state touched: %rbx only (saved and restored); %rsp is balanced exactly.
 */

        .text
        .globl  lower_bound
        .type   lower_bound, @function
        .p2align 4
lower_bound:
        /* endbr64 -- harmless NOP unless CET-IBT is enforced on the call */
        .byte   0xf3, 0x0f, 0x1e, 0xfa

        pushq   %rbx                    /* one callee-saved scratch register */

        testq   %rdx, %rdx              /* q >= 1 by contract; skip if q == 0 */
        jz      .Ldone

        /*
         * Persistent register map:
         *   %rdi = n                      (constant during the loop)
         *   %rsi = sorted                 (constant base pointer)
         *   %rdx = number of keys left    (decremented to 0)
         *   %rcx = keys pointer           (advances by 8 per key)
         *   %r8  = idx pointer            (advances by 8 per key)
         * Transient map inside the inner loop:
         *   %r11 = current key, %rax = lo, %r10 = hi,
         *   %r9  = mid, %rbx = mid + 1
         */

        .p2align 4
.Lnext_key:
        movq    (%rcx), %r11            /* key = *keys                  */
        addq    $8, %rcx
        xorl    %eax, %eax              /* lo = 0                       */
        movq    %rdi, %r10              /* hi = n                       */

        .p2align 4
.Lsearch:
        cmpq    %r10, %rax              /* lo ? hi  (both are >= 0)     */
        jae     .Lfound                 /* lo == hi: converged          */
        leaq    (%rax,%r10), %r9
        shrq    $1, %r9                 /* mid = (lo + hi) >> 1         */
                                        /*      = lo + ((hi - lo) >> 1) */
        leaq    1(%r9), %rbx            /* mid + 1                      */
        cmpq    (%rsi,%r9,8), %r11      /* signed: key ? sorted[mid]    */
        cmovgq  %rbx, %rax              /* key >  value -> lo = mid + 1 */
        cmovleq %r9, %r10               /* key <= value -> hi = mid     */
        jmp     .Lsearch

.Lfound:
        movq    %rax, (%r8)             /* *idx = lo                    */
        addq    $8, %r8
        decq    %rdx
        jnz     .Lnext_key

.Ldone:
        popq    %rbx
        ret

        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
