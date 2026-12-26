/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx);
 *
 * System V AMD64: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx.
 * Uses caller-saved registers only; no stack frame, no calls.
 *
 * Register allocation:
 *   rdi = n (constant across keys)        rsi = sorted base
 *   rdx = remaining key count             rcx = keys cursor
 *   r8  = idx cursor
 *   r10 = current key                     r11 = lo
 *   rax = hi                              r9  = mid (becomes mid+1)
 */

	.text
	.globl	lower_bound
	.type	lower_bound, @function
lower_bound:
.Lnext_key:
	mov	(%rcx), %r10		/* r10 = keys[t] */
	xor	%r11d, %r11d		/* lo = 0 */
	mov	%rdi, %rax		/* hi = n; lo < hi holds since n >= 1 */
.Lbody:
	/* mid = lo + (hi - lo) / 2 */
	mov	%rax, %r9
	sub	%r11, %r9		/* hi - lo >= 1 */
	shr	$1, %r9			/* unsigned shift is fine: hi - lo > 0 */
	add	%r11, %r9		/* r9 = mid, 0 <= mid < hi <= n */

	/*
	 * if (sorted[mid] < key) lo = mid + 1; else hi = mid;
	 * Both updates are done branchlessly from one signed compare.
	 */
	cmp	%r10, (%rsi,%r9,8)	/* flags from sorted[mid] - key */
	cmovge	%r9, %rax		/* sorted[mid] >= key -> hi = mid */
	lea	1(%r9), %r9		/* r9 = mid + 1; lea leaves flags intact */
	cmovl	%r9, %r11		/* sorted[mid] <  key -> lo = mid + 1 */

	cmp	%r11, %rax		/* flags from hi - lo */
	jg	.Lbody			/* loop while lo < hi */

	mov	%r11, (%r8)		/* idx[t] = lo */
	add	$8, %rcx		/* next key */
	add	$8, %r8			/* next result slot */
	dec	%rdx
	jg	.Lnext_key

	ret
	.size	lower_bound, .-lower_bound

	.section	.note.GNU-stack,"",@progbits
