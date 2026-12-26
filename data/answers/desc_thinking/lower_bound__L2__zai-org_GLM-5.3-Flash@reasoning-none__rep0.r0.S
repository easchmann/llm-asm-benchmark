/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *
 * For each t in [0, q):
 *     idx[t] = min { i in [0, n] : i == n or sorted[i] >= keys[t] }
 *
 * For every query key a binary search is run over the non-decreasing
 * array `sorted` (which may contain repeated values).  The search keeps
 * a bracket [lo, hi] (closed) with the invariant
 *
 *     lo <= idx[t] <= hi,
 *
 * and repeatedly probes mid = lo + (hi - lo) / 2 (mid < hi while
 * lo < hi, so the probe is always a valid index into sorted[]):
 *
 *   - sorted[mid] >= key : result is <= mid      -> hi = mid
 *   - sorted[mid] <  key : result is >= mid + 1  -> lo = mid + 1
 *
 * Each step strictly shrinks the bracket, so after at most
 * floor(log2(n)) + 1 steps lo == hi and the bracket holds the final
 * result (which may be n when every element is smaller than the key).
 * On equality the "hi = mid" branch is taken, which yields the leftmost
 * occurrence exactly as required by ">=".
 *
 * The updates are data-driven through conditional moves, so the only
 * branch in the hot path is the (well-predicted) loop-exit test.  All
 * comparisons are signed 64-bit, matching the `long` element type.
 *
 * No stack frame and no calls to other functions are needed; every
 * register used (rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11) is
 * caller-saved under the System V AMD64 ABI.
 *
 * Argument mapping (SysV): rdi = n, rsi = sorted, rdx = q,
 *                          rcx = keys, r8 = idx
 */
	.text
	.p2align 4
	.globl lower_bound
	.type lower_bound, @function
lower_bound:
	/* rdx = keys + 8*q : one-past-the-end pointer over the query keys */
	lea	(%rcx,%rdx,8), %rdx

.Lnext_key:				/* iterate over all q keys */
	cmp	%rdx, %rcx
	je	.Lall_done
	movq	(%rcx), %r9		/* r9 = current query key */
	xorl	%r10d, %r10d		/* r10 = lo = 0 */
	movq	%rdi, %r11		/* r11 = hi = n */

	.p2align 4
.Lsearch:				/* loop while lo < hi */
	movq	%r11, %rax
	subq	%r10, %rax		/* rax = hi - lo */
	je	.Lfound			/* lo == hi  ->  answer found */
	shrq	$1, %rax		/* rax = (hi - lo) / 2 */
	addq	%r10, %rax		/* rax = mid = lo + (hi - lo) / 2 */
	cmpq	%r9, (%rsi,%rax,8)	/* flags: sorted[mid] - key  (signed) */
	cmovge	%rax, %r11		/* sorted[mid] >= key -> hi = mid */
	leaq	1(%rax), %rax		/* rax = mid + 1  (lea leaves flags intact) */
	cmovl	%rax, %r10		/* sorted[mid] <  key -> lo = mid + 1 */
	jmp	.Lsearch

.Lfound:
	movq	%r10, (%r8)		/* idx[t] = lo */
	addq	$8, %rcx		/* advance to next key */
	addq	$8, %r8			/* advance to next output slot */
	jmp	.Lnext_key

.Lall_done:
	ret
	.size lower_bound, .-lower_bound
