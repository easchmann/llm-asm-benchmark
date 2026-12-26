	.text
	.globl	lower_bound
	.type	lower_bound, @function
/* void lower_bound(long n, const long *sorted, long q,
		    const long *keys, long *idx)
   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx */
lower_bound:
	pushq	%rbx
	xorl	%eax, %eax		/* t = 0 */
	testq	%rdx, %rdx
	jle	.Ldone
.Louter:
	movq	(%rcx,%rax,8), %r9	/* r9  = keys[t] */
	xorl	%r10d, %r10d		/* r10 = lo = 0 */
	movq	%rdi, %r11		/* r11 = hi = n */
.Linner:
	cmpq	%r11, %r10
	jge	.Lstore			/* while (lo < hi) */
	movq	%r11, %rbx
	subq	%r10, %rbx
	shrq	$1, %rbx
	addq	%r10, %rbx		/* rbx = mid = lo + (hi - lo) / 2 */
	cmpq	%r9, (%rsi,%rbx,8)	/* sorted[mid] - keys[t] */
	jl	.Lset_lo		/* sorted[mid] < keys[t] ? */
	movq	%rbx, %r11		/* hi = mid */
	jmp	.Linner
.Lset_lo:
	leaq	1(%rbx), %r10		/* lo = mid + 1 */
	jmp	.Linner
.Lstore:
	movq	%r10, (%r8,%rax,8)	/* idx[t] = lo */
	incq	%rax
	cmpq	%rdx, %rax
	jl	.Louter
.Ldone:
	popq	%rbx
	ret
	.size	lower_bound, .-lower_bound

	.section	.note.GNU-stack,"",@progbits
