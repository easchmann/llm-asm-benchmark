	.text
	.globl	lower_bound
	.type	lower_bound, @function
lower_bound:
	/* rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx */

.Lnext_key:
	movq	(%rcx), %r10		/* current key */
	xorl	%r11d, %r11d		/* lo = 0 */
	movq	%rdi, %rax		/* hi = n */

.Lsearch:
	cmpq	%rax, %r11
	jge	.Lstore			/* signed lo >= hi: search finished */

	leaq	(%r11, %rax), %r9
	shrq	$1, %r9			/* mid = (lo + hi) >> 1 */

	/* Compare the key with sorted[mid], using a signed comparison. */
	cmpq	(%rsi, %r9, 8), %r10
	jg	.Lraise_lo		/* sorted[mid] < key */

	movq	%r9, %rax		/* hi = mid */
	jmp	.Lsearch

.Lraise_lo:
	leaq	1(%r9), %r11		/* lo = mid + 1 */
	jmp	.Lsearch

.Lstore:
	movq	%r11, (%r8)
	addq	$8, %rcx
	addq	$8, %r8
	decq	%rdx
	jnz	.Lnext_key

	ret
	.size	lower_bound, .-lower_bound

	.section .note.GNU-stack,"",@progbits
