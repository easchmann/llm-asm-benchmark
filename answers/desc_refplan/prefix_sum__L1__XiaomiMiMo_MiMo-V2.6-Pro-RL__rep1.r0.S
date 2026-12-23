/*
 * void prefix_sum(long n, const long *a, long *out)
 *   System V: n in %rdi, a in %rsi, out in %rdx
 *   out[i] = a[0] + ... + a[i]  (64-bit wrapping add)
 *   No calls, no stack usage, only caller-saved registers.
 */

	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	leaq	(%rsi,%rdi,8), %r8	/* r8 = a + 8*n  (one past last element) */
	xorl	%eax, %eax		/* sum = 0 */

	cmpq	%r8, %rsi		/* n == 0 (defensive; n >= 1 in spec) */
	je	.Ldone

	leaq	32(%rsi), %r10
	cmpq	%r8, %r10
	ja	.Ltail			/* fewer than 4 elements -> tail loop */

	/* Unrolled scalar loop: 4 elements per iteration. */
.Lblock4:
	movq	(%rsi), %r10
	movq	8(%rsi), %r11
	movq	16(%rsi), %rcx
	movq	24(%rsi), %rdi		/* %rdi (n) is no longer needed */

	addq	%r10, %rax
	movq	%rax, (%rdx)
	addq	%r11, %rax
	movq	%rax, 8(%rdx)
	addq	%rcx, %rax
	movq	%rax, 16(%rdx)
	addq	%rdi, %rax
	movq	%rax, 24(%rdx)

	addq	$32, %rsi
	addq	$32, %rdx

	leaq	32(%rsi), %r10
	cmpq	%r8, %r10
	jbe	.Lblock4

	/* Iterate over the remaining 0..3 elements. */
.Ltail:
	cmpq	%r8, %rsi
	jae	.Ldone
.Lscalar:
	addq	(%rsi), %rax
	movq	%rax, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	cmpq	%r8, %rsi
	jb	.Lscalar

.Ldone:
	ret
	.size	prefix_sum, .-prefix_sum

	.section	.note.GNU-stack,"",@progbits
