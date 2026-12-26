	.text
	.globl	lower_bound
	.type	lower_bound, @function

/* void lower_bound(long n, const long *sorted, long q,
                    const long *keys, long *idx)
 *
 * rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 */
lower_bound:
.Lquery_loop:
	movq	(%rcx), %r9		/* key */
	xorl	%r10d, %r10d		/* lo = 0 */
	movq	%rdi, %r11		/* hi = n */

	.p2align 4
.Lsearch_loop:
	cmpq	%r11, %r10
	jae	.Lsearch_done

	/* mid = lo + (hi - lo) / 2 */
	movq	%r11, %rax
	subq	%r10, %rax
	shrq	%rax
	addq	%r10, %rax

	/* If sorted[mid] >= key, search [lo, mid).
	   Otherwise, search [mid + 1, hi). */
	cmpq	%r9, (%rsi,%rax,8)
	jge	.Ltake_left
	leaq	1(%rax), %r10
	jmp	.Lsearch_loop

.Ltake_left:
	movq	%rax, %r11
	jmp	.Lsearch_loop

.Lsearch_done:
	movq	%r10, (%r8)
	addq	$8, %rcx
	addq	$8, %r8
	decq	%rdx
	jne	.Lquery_loop
	ret

	.size	lower_bound, .-lower_bound
	.section	.note.GNU-stack,"",@progbits
