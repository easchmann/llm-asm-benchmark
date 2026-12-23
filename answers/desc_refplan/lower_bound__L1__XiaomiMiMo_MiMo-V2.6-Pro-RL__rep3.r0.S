	.file	"lower_bound.S"

	.text
	.p2align 4,,15
	.globl	lower_bound
	.type	lower_bound, @function
lower_bound:
	/*
	 * System V AMD64:
	 *   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
	 *   r10 = key, r11 = lo, rax = hi, r9 = mid
	 * Only caller-saved registers are used, nothing is saved.
	 */
	test	%rdx, %rdx		/* q == 0 -> nothing to do */
	jz	.Lret

	.p2align 4
.Lquery:
	mov	(%rcx), %r10		/* key = keys[t] */
	xor	%r11, %r11		/* lo = 0 */
	mov	%rdi, %rax		/* hi = n */

	.p2align 4
.Lsearch:
	cmp	%rax, %r11		/* flags for lo - hi */
	jae	.Lwrite			/* lo >= hi -> lo is the answer */
	lea	(%r11,%rax), %r9	/* lo + hi (no overflow: both <= n) */
	shr	$1, %r9			/* mid = (lo + hi) / 2 (logical, >= 0) */
	cmpq	%r10, (%rsi,%r9,8)	/* flags for sorted[mid] - key */
	jl	.Ladvance_lo		/* sorted[mid] <  key -> lo = mid + 1 */
	mov	%r9, %rax		/* sorted[mid] >= key -> hi = mid */
	jmp	.Lsearch

.Ladvance_lo:
	lea	1(%r9), %r11		/* lo = mid + 1 (always <= hi) */
	jmp	.Lsearch

.Lwrite:
	mov	%r11, (%r8)		/* idx[t] = lo */
	add	$8, %rcx		/* keys++ */
	add	$8, %r8			/* idx++ */
	dec	%rdx			/* q-- */
	jnz	.Lquery

.Lret:
	ret
	.size	lower_bound, .-lower_bound

	.section	.note.GNU-stack,"",@progbits
