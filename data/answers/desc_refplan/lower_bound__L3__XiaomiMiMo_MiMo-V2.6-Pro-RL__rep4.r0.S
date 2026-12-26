	.text
	.globl	lower_bound
	.type	lower_bound, @function
lower_bound:
	/* System V: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx */
	testq	%rdx, %rdx		/* q >= 1 by contract; guard anyway */
	jle	.Ldone

.Lkey_loop:
	movq	(%rcx), %r10		/* r10 = key */
	xorl	%r11d, %r11d		/* lo = 0 */
	movq	%rdi, %rax		/* hi = n */

	.p2align 4
.Lsearch:
	cmpq	%rax, %r11		/* flags = lo - hi */
	jge	.Lfound			/* lo >= hi  ->  answer is lo */
	leaq	(%r11,%rax), %r9	/* r9 = lo + hi (no overflow for valid n) */
	shrq	$1, %r9			/* mid = (lo + hi) >> 1, mid < hi <= n */
	cmpq	(%rsi,%r9,8), %r10	/* flags = key - sorted[mid]  (signed) */
	jg	.Ltoo_small		/* sorted[mid] < key  ->  lo = mid + 1 */
	movq	%r9, %rax		/* else hi = mid */
	jmp	.Lsearch

.Ltoo_small:
	leaq	1(%r9), %r11		/* lo = mid + 1 */
	jmp	.Lsearch

.Lfound:
	movq	%r11, (%r8)		/* idx[i] = lo */
	addq	$8, %rcx		/* next key */
	addq	$8, %r8			/* next output slot */
	decq	%rdx
	jnz	.Lkey_loop

.Ldone:
	ret
	.size	lower_bound, .-lower_bound

	.section	.note.GNU-stack,"",@progbits
