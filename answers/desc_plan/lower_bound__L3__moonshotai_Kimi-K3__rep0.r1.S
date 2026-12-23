	.text
	.globl	lower_bound
	.type	lower_bound, @function
# void lower_bound(long n, const long *sorted, long q,
#                  const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# Pure scalar, branchless binary search (lower_bound) per key:
#   lo = 0, len = n
#   while (len > 0):
#       half = len >> 1
#       mid  = lo + half
#       if (sorted[mid] < key) { lo = mid + 1; len = len - half - 1; }
#       else                   { len = half; }
#   *idx++ = lo
#
# Invariants: 0 <= lo <= lo+len <= n, so 0 <= mid < n: every load is
# in bounds.  len strictly decreases every iteration, so the inner
# loop always terminates in O(log n) steps.
#
# Register use inside the loops:
#   rdi = n (kept), rsi = sorted base
#   rdx = remaining-key counter, rcx = keys cursor, r8 = idx cursor
#   r9  = current key, r10 = lo, r11 = len (then len-half-1),
#   rax = half (then next len), rbx = mid, r12 = mid+1
lower_bound:
	pushq	%rbx
	pushq	%r12

	testq	%rdx, %rdx
	jz	.Ldone				/* nothing to do if q == 0 */

.Lkey_loop:
	movq	(%rcx), %r9			/* r9 = key */
	xorl	%r10d, %r10d			/* lo = 0 */
	movq	%rdi, %r11			/* len = n */
	testq	%r11, %r11
	jz	.Lstore				/* n == 0 -> answer is 0 */

.Lsearch:
	movq	%r11, %rax
	shrq	$1, %rax			/* rax = half = len >> 1 */
	leaq	(%r10,%rax), %rbx		/* rbx = mid = lo + half */
	subq	%rax, %r11
	decq	%r11				/* r11 = len - half - 1 */
	leaq	1(%rbx), %r12			/* r12 = mid + 1 */
	cmpq	(%rsi,%rbx,8), %r9		/* flags: key - sorted[mid] */
	cmovg	%r12, %r10			/* sorted[mid] < key: lo = mid+1 */
	cmovg	%r11, %rax			/* take ? len-half-1 : half */
	movq	%rax, %r11			/* len = next len */
	testq	%r11, %r11
	jnz	.Lsearch

.Lstore:
	movq	%r10, (%r8)			/* *idx = lo */
	addq	$8, %rcx			/* ++keys */
	addq	$8, %r8				/* ++idx */
	decq	%rdx
	jnz	.Lkey_loop

.Ldone:
	popq	%r12
	popq	%rbx
	ret
	.size	lower_bound, .-lower_bound
	.section	.note.GNU-stack,"",@progbits
