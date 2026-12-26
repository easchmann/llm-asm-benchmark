/*
 * void sort8(long n, long *a);
 *
 * Sorts each consecutive group of 8 elements of a into ascending (signed)
 * order, in place.  n is a positive multiple of 8.
 *
 * System V AMD64: n in rdi, a in rsi.  Only caller-saved registers are
 * used and no other function is called.
 */

	.text
	.globl	sort8
	.type	sort8, @function
sort8:
	shrq	$3, %rdi			/* rdi = number of groups of 8 */
	jz	.Lret				/* n == 0: nothing to do */

.Lgroup:
	movl	$1, %ecx			/* i = 1 */
.Li:
	movq	(%rsi,%rcx,8), %rax		/* key = a[i] */
	leaq	-1(%rcx), %rdx			/* j = i - 1 */

.Lj:
	testq	%rdx, %rdx			/* while j >= 0 ... */
	js	.Lplace
	movq	(%rsi,%rdx,8), %r8		/* ... and a[j] > key (signed) */
	cmpq	%rax, %r8
	jle	.Lplace
	movq	%r8, 8(%rsi,%rdx,8)		/* a[j+1] = a[j] */
	decq	%rdx
	jmp	.Lj

.Lplace:
	movq	%rax, 8(%rsi,%rdx,8)		/* a[j+1] = key */
	incq	%rcx
	cmpq	$8, %rcx
	jne	.Li

	addq	$64, %rsi			/* next group of 8 longs */
	decq	%rdi
	jnz	.Lgroup

.Lret:
	ret
	.size	sort8, .-sort8

	.section	.note.GNU-stack,"",@progbits
