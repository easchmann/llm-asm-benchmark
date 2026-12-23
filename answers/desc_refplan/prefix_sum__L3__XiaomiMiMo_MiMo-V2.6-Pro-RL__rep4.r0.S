	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
	.p2align 4
prefix_sum:
	/* System V: rdi = n, rsi = a, rdx = out.  Only caller-saved
	   registers are used, so nothing needs to be preserved. */
	xorl	%eax, %eax		/* rax = running sum = 0 */
	xorl	%ecx, %ecx		/* rcx = i = 0 */

	testq	%rdi, %rdi
	jle	.Ldone			/* n <= 0: nothing to do (n >= 1 per contract) */

	.p2align 4
.Lloop:
	addq	(%rsi,%rcx,8), %rax	/* rax += a[i]                */
	movq	%rax, (%rdx,%rcx,8)	/* out[i] = rax (inclusive sum) */
	incq	%rcx			/* i++                        */
	cmpq	%rdi, %rcx
	jl	.Lloop			/* signed compare: i < n      */

.Ldone:
	ret
	.size	prefix_sum, .-prefix_sum

	.section	.note.GNU-stack,"",@progbits
