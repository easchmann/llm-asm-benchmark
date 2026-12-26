	.text
	.globl	lower_bound
	.type	lower_bound, @function
	.p2align	4,,15

lower_bound:
	pushq	%rbx

	/*
	 * Outer-loop state:
	 *   rdi = n, rsi = sorted, rdx = number of keys remaining
	 *   rcx = current key, r8 = current output element
	 *
	 * Each binary search maintains pos and len with pos + len <= n.
	 * While len > 1, compare sorted[pos + len/2 - 1] with the key and
	 * conditionally advance pos by len/2.  All searches are branchless
	 * except for the loop control.
	 */
.Lnext_key:
	movq	(%rcx), %r9		/* key */
	addq	$8, %rcx
	xorl	%r10d, %r10d		/* pos = 0 */
	movq	%rdi, %r11		/* len = n */

.Lsearch_loop:
	cmpq	$1, %r11
	jbe	.Llast_element

	movq	%r11, %rax
	shrq	$1, %rax		/* half = len / 2 */
	leaq	(%r10,%rax), %rbx	/* candidate = pos + half */

	/* signed comparison: sorted[candidate - 1] < key */
	cmpq	%r9, -8(%rsi,%rbx,8)
	cmovlq	%rbx, %r10		/* if true, pos = candidate */
	subq	%rax, %r11		/* len -= half */
	jmp	.Lsearch_loop

.Llast_element:
	/* len == 1 and pos < n.  Include the last possible advancement. */
	cmpq	%r9, (%rsi,%r10,8)
	setl	%al			/* sorted[pos] < key */
	movzbl	%al, %eax
	addq	%r10, %rax

	movq	%rax, (%r8)
	addq	$8, %r8
	decq	%rdx
	jne	.Lnext_key

	popq	%rbx
	ret

	.size	lower_bound, .-lower_bound
	.section	.note.GNU-stack,"",@progbits
