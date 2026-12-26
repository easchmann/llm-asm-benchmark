/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx);
 *
 * System V AMD64 ABI:
 *   rdi = n      (number of elements in sorted)
 *   rsi = sorted (const long *, non-decreasing)
 *   rdx = q      (number of queries)
 *   rcx = keys   (const long *)
 *   r8  = idx    (long * output)
 *
 * For every key k = keys[t] the routine finds the smallest index i in
 * [0, n] with sorted[i] >= k (i == n when k is larger than everything)
 * and stores it in idx[t].
 *
 * Only rbx is used as a callee-saved register (saved/restored here).
 * All comparisons are signed, matching the C code on "long".
 */

	.text
	.globl	lower_bound
	.type	lower_bound, @function
	.p2align	4
lower_bound:
	pushq	%rbx			/* %rbx = current key */

	testq	%rdx, %rdx		/* q == 0 ? (not expected) */
	jz	.Lret
	testq	%rdi, %rdi		/* n == 0 ? (not expected) */
	jz	.Lzero_n

.Lquery:
	movq	(%rcx), %rbx		/* key = keys[t] */
	addq	$8, %rcx

	xorl	%r9d, %r9d		/* lo = 0 */
	movq	%rdi, %r10		/* hi = n */

	/*
	 * Mechanical view of one search step (branch free, all updates
	 * are conditional moves):
	 *
	 *   mid = (lo + hi) / 2           (lo + hi fits into 64 bits)
	 *   if (sorted[mid] < key) lo = mid + 1; else hi = mid;
	 *
	 * While lo < hi we always have 0 <= mid < n, so the load is
	 * inside the array.
	 */
	.p2align	4
.Lsearch:
	leaq	(%r10,%r9), %rax		/* rax = lo + hi        */
	shrq	%rax				/* rax = mid            */
	leaq	1(%rax), %r11			/* r11 = mid + 1        */
	cmpq	%rbx, (%rsi,%rax,8)		/* flags: sorted[mid] - key */
	cmovl	%r11, %r9			/* sorted[mid] <  key -> lo = mid + 1 */
	cmovge	%rax, %r10			/* sorted[mid] >= key -> hi = mid     */
	cmpq	%r9, %r10			/* lo < hi ?            */
	ja	.Lsearch

	movq	%r9, (%r8)			/* idx[t] = lo          */
	addq	$8, %r8
	decq	%rdx
	jnz	.Lquery

.Lret:
	popq	%rbx
	ret

	/* Defensive path: n == 0 -> every lower bound is 0. */
.Lzero_n:
	movq	$0, (%r8)
	addq	$8, %r8
	decq	%rdx
	jnz	.Lzero_n
	jmp	.Lret

	.size	lower_bound, .-lower_bound

	.section	.note.GNU-stack,"",@progbits
