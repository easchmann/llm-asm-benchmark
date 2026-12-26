/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx);
 *
 * System V AMD64 ABI:
 *   rdi = n       number of elements in sorted
 *   rsi = sorted  non-decreasing array of long
 *   rdx = q       number of queries
 *   rcx = keys    array of q query keys
 *   r8  = idx     output array of q longs
 *
 * Register allocation (r12 is callee-saved; pushed in the prologue):
 *   r12 = n                 rsi = sorted
 *   rcx = &keys[t]          r8  = &idx[t]
 *   rdx = queries remaining r9  = keys[t]
 *   r10 = lo                r11 = hi
 *   rax = mid               rdi = mid + 1  (scratch inside search loop)
 */

	.text
	.p2align 4
	.globl	lower_bound
	.type	lower_bound, @function
lower_bound:
	pushq	%r12			/* callee-saved, used to hold n */

	movq	%rdi, %r12		/* r12 = n */

	.p2align 4
.Lnext:					/* outer loop: one binary search per query */
	movq	(%rcx), %r9		/* r9 = key = keys[t]        */
	xorl	%r10d, %r10d		/* r10 = lo = 0              */
	movq	%r12, %r11		/* r11 = hi = n              */
	testq	%r12, %r12
	jz	.Lstore			/* n == 0 (not expected): idx[t] = 0 */

	.p2align 4
.Lsearch:				/* branchless binary search  */
	leaq	(%r10,%r11), %rax	/* rax = lo + hi  (no overflow) */
	shrq	$1, %rax		/* rax = mid = (lo+hi)/2       */
	leaq	1(%rax), %rdi		/* rdi = mid + 1               */
	cmpq	%r9, (%rsi,%rax,8)	/* sorted[mid] ? key  (signed) */
	cmovl	%rdi, %r10		/* sorted[mid] <  key -> lo = mid+1 */
	cmovge	%rax, %r11		/* sorted[mid] >= key -> hi = mid   */
	cmpq	%r11, %r10		/* lo < hi ?                   */
	jb	.Lsearch

.Lstore:
	movq	%r10, (%r8)		/* idx[t] = lo                 */
	addq	$8, %rcx		/* ++keys                      */
	addq	$8, %r8			/* ++idx                       */
	decq	%rdx			/* --q                         */
	jnz	.Lnext

	popq	%r12
	ret

	.size	lower_bound, .-lower_bound

	.section	.note.GNU-stack,"",@progbits
