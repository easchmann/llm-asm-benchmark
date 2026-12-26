/* sort8(long n, long *a)
 *
 * System V AMD64: n in %rdi, a in %rsi.
 * The array is divided into n/8 consecutive groups of 8 elements; each
 * group is sorted in place with an insertion sort (signed comparisons).
 */

	.text
	.globl	sort8
	.type	sort8, @function
	.p2align 4
sort8:
	shrq	$3, %rdi		/* %rdi = number of groups = n/8 */
	jz	.Lreturn		/* n == 0: nothing to do (safety) */

	.p2align 4
.Lgroup:
	xorl	%ecx, %ecx		/* i = 0 */
.Li:
	incq	%rcx			/* i = 1 .. 7 (zero-extends to %rcx) */
	movq	(%rsi,%rcx,8), %rax	/* key = a[i] */
	leaq	-1(%rcx), %rdx		/* j = i - 1 */
.Lj:
	testq	%rdx, %rdx
	js	.Linsert		/* j < 0 => place key at a[0] */
	cmpq	%rax, (%rsi,%rdx,8)	/* a[j] ? key  (signed) */
	jle	.Linsert		/* a[j] <= key => key goes here */
	movq	(%rsi,%rdx,8), %r8
	movq	%r8, 8(%rsi,%rdx,8)	/* a[j+1] = a[j]  (shift right) */
	decq	%rdx			/* j-- */
	jmp	.Lj
.Linsert:
	movq	%rax, 8(%rsi,%rdx,8)	/* a[j+1] = key */
	cmpq	$7, %rcx
	jne	.Li			/* next i in the same group */

	addq	$64, %rsi		/* next group of 8 longs */
	decq	%rdi
	jnz	.Lgroup
.Lreturn:
	ret
	.size	sort8, .-sort8

	.section .note.GNU-stack,"",@progbits
