	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	/* rdi = n, rsi = a, rdx = out */
	xorq	%rax, %rax		/* s = 0 */
	testq	%rdi, %rdi		/* n <= 0? (defensive; n >= 1 in spec) */
	jle	.Ldone

	leaq	(%rsi,%rdi,8), %r8	/* r8 = one past the end of a */

	.p2align 4
.Lloop:
	addq	(%rsi), %rax		/* s = s + a[i] */
	movq	%rax, (%rdx)		/* out[i] = s */
	addq	$8, %rsi		/* advance a   */
	addq	$8, %rdx		/* advance out */
	cmpq	%r8, %rsi		/* reached end? */
	jne	.Lloop

.Ldone:
	ret
	.size	prefix_sum, .-prefix_sum

	.section	.note.GNU-stack,"",@progbits
