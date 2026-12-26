/*
 * lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * For every key keys[i], 0 <= i < q, find the index of the first element of
 * sorted[] that is not smaller than the key, or n if no such element exists,
 * and store it in idx[i].  sorted[0..n-1] is non-decreasing and may contain
 * duplicates.  idx = number of elements strictly smaller than the key.
 *
 * GNU assembler, AT&T syntax, x86-64 Linux, System V AMD64 ABI.
 * Pure scalar core; no calls, no AVX-512, all sizes taken from arguments.
 *
 * Arguments on entry (System V):
 *   rdi = n        rsi = sorted      rdx = q
 *   rcx = keys     r8  = idx
 *
 * Registers inside the routine:
 *   kept : rdi (n), rsi (sorted)
 *   cursors: rcx (keys cursor), rdx (keys one-past-end), r8 (idx cursor)
 *   search: r9 (key), r10 (lo, inclusive), r11 (hi, exclusive), rax/rbx scratch
 *
 * Clobbers: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, flags.
 * Saves/restores: rbx (callee-saved).  No other callee-saved regs are touched.
 */

        .text
        .p2align 4
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        pushq   %rbx                    /* save callee-saved scratch register */

        leaq    (%rcx,%rdx,8), %rdx     /* rdx = keys + q  (one past the end) */
        cmpq    %rdx, %rcx              /* defensive: q == 0 -> nothing to do */
        je      .Ldone

.Lnext_key:                             /* ---- one key per iteration ---- */
        movq    (%rcx), %r9             /* key = *keys++ */
        addq    $8, %rcx

        /* Binary search over the half-open interval [lo, hi) with invariants:
         *   every sorted[i] with i <  lo is <  key
         *   every sorted[i] with i >= hi is >= key
         * (hi == n denotes the virtual position past the last element).
         * Terminates with lo == hi == answer.  The taken/untaken cases of
         * each step are collapsed with conditional moves (branchless body). */
        xorl    %r10d, %r10d            /* lo = 0 */
        movq    %rdi, %r11              /* hi = n */

.Lsearch:                               /* ---- one branchless search step ---- */
        movq    %r11, %rax
        subq    %r10, %rax              /* gap  = hi - lo  (> 0) */
        shrq    $1, %rax                /* half = gap / 2 */
        addq    %r10, %rax              /* mid  = lo + half,  lo <= mid < hi */
        leaq    1(%rax), %rbx           /* mid + 1 */

        cmpq    %r9, (%rsi,%rax,8)      /* flags <- sorted[mid] - key */
        cmovl   %rbx, %r10              /* sorted[mid] <  key : lo = mid + 1 */
        cmovge  %rax, %r11              /* sorted[mid] >= key : hi = mid      */

        cmpq    %r11, %r10              /* lo - hi */
        jl      .Lsearch                /* while (lo < hi) */

        /* lo == hi: position of the first element >= key (== n if none). */
        movq    %r10, (%r8)             /* *idx++ = answer */
        addq    $8, %r8

        cmpq    %rdx, %rcx              /* keys cursor == end ? */
        jne     .Lnext_key

.Ldone:
        popq    %rbx
        ret
        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
