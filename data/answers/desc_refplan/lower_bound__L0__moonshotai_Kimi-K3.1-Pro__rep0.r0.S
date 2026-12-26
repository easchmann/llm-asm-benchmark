	.text
	.globl	lower_bound
	.type	lower_bound, @function
lower_bound:
	testq	%rdx, %rdx
	jz	.Lreturn

.Lnext_key:
	movq	(%rcx), %r10		/* key */
	xorl	%r11d, %r11d		/* lo = 0 */
	movq	%rdi, %rax		/* hi = n */

.Lsearch:
	cmpq	%rax, %r11		/* lo - hi */
	jge	.Lfound

	movq	%rax, %r9
	subq	%r11, %r9		/* hi - lo */
	shrq	$1, %r9
	addq	%r11, %r9		/* mid = lo + (hi - lo) / 2 */

	cmpq	%r10, (%rsi,%r9,8)	/* sorted[mid] - key */
	jl	.Lless

	movq	%r9, %rax		/* hi = mid */
	jmp	.Lsearch

.Lless:
	leaq	1(%r9), %r11		/* lo = mid + 1 */
	jmp	.Lsearch

.Lfound:
	movq	%r11, (%r8)		/* idx[t] = lo */
	addq	$8, %rcx
	addq	$8, %r8
	decq	%rdx
	jnz	.Lnext_key

.Lreturn:
	ret
	.size	lower_bound, .-lower_bound

	.section	.note.GNU-stack,"",@progbits
