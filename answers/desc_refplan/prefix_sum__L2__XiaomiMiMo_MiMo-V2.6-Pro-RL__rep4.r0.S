	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	/* rdi = n, rsi = a, rdx = out */
	testq	%rdi, %rdi
	jle	.Ldone			/* n >= 1 by contract; guard anyway */

	/* Pointers instead of scaled indexing: one add per iteration. */
	xorl	%eax, %eax		/* running sum = 0 */
	movq	%rdi, %rcx		/* loop counter = n */
	leaq	(%rsi,%rdi,8), %rdi	/* rdi = one past end of a  (Reload counter first) */

.Lloop:
	addq	(%rsi), %rax		/* sum += *a    (wraps on overflow)     */
	movq	%rax, (%rdx)		/* *out = sum                           */
	addq	$8, %rsi		/* a++                                  */
	addq	$8, %rdx		/* out++                                */
	decq	%rcx
	jnz	.Lloop

.Ldone:
	ret
	.size	prefix_sum, .-prefix_sum

	.section .note.GNU-stack,"",@progbits
