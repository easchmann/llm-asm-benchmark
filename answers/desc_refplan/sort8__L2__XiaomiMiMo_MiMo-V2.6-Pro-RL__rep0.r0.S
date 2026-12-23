/*
 * void sort8(long n, long *a);
 *
 * Sorts each block of 8 consecutive 64-bit signed elements of a in place.
 * n is a positive multiple of 8.
 *
 * System V AMD64: n in %rdi, a in %rsi.
 */

	.section	.text
	.globl	sort8
	.type	sort8, @function
sort8:
	/* %rdi = group count = n / 8, %rsi = pointer to current group */
	shrq	$3, %rdi
	testq	%rdi, %rdi
	je	.Ldone

.Lgroup:
	movq	$1, %rcx		/* i = 1 */

.Louter:
	movq	(%rsi,%rcx,8), %rax	/* key = a[i] */
	leaq	-1(%rcx), %rdx		/* j = i - 1 */

.Linner:
	testq	%rdx, %rdx		/* j >= 0 ? */
	js	.Lplace
	movq	(%rsi,%rdx,8), %r8	/* %r8 = a[j] */
	cmpq	%rax, %r8		/* signed compare a[j] ? key */
	jle	.Lplace			/* a[j] <= key  -> done shifting */
	movq	%r8, 8(%rsi,%rdx,8)	/* a[j+1] = a[j] */
	decq	%rdx
	jmp	.Linner

.Lplace:
	movq	%rax, 8(%rsi,%rdx,8)	/* a[j+1] = key */
	incq	%rcx			/* i++ */
	cmpq	$8, %rcx
	jne	.Louter			/* i = 1 .. 7 */

	addq	$64, %rsi		/* next group of 8 elements */
	decq	%rdi
	jne	.Lgroup

.Ldone:
	ret
	.size	sort8, .-sort8

	.section	.note.GNU-stack,"",@progbits
