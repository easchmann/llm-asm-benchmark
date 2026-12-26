/* sort8.S
 *
 * void sort8(long n, long *a);
 *
 * Sorts every group of 8 consecutive elements of a[] in place, using a
 * signed 64-bit insertion sort (n is a positive multiple of 8).
 *
 * System V AMD64: n in %rdi, a in %rsi.  Only caller-saved registers are
 * used, so nothing needs to be saved.  No other function is called.
 */

	.file	"sort8.S"
	.text
	.globl	sort8
	.type	sort8, @function
sort8:
	shrq	$3, %rdi		/* rdi = number of groups = n / 8 */
	.p2align 4

.Lgroup:
	testq	%rdi, %rdi
	je	.Ldone			/* no groups left -> return */

	/* insertion sort the 8 longs at (%rsi) ... 56(%rsi) */
	movl	$1, %ecx		/* i = 1 */
	.p2align 4

.Li:
	movq	(%rsi,%rcx,8), %rax	/* key = a[i]  (signed 64-bit) */
	leaq	-1(%rcx), %rdx		/* j = i - 1 */

.Lj:
	testq	%rdx, %rdx
	js	.Linsert		/* j < 0 -> insert key at j+1 */
	movq	(%rsi,%rdx,8), %r8	/* tmp = a[j] */
	cmpq	%rax, %r8		/* signed compare a[j] ? key */
	jle	.Linsert		/* a[j] <= key -> insert key at j+1 */
	movq	%r8, 8(%rsi,%rdx,8)	/* a[j+1] = a[j] */
	decq	%rdx
	jmp	.Lj

.Linsert:
	leaq	1(%rdx), %rdx
	movq	%rax, (%rsi,%rdx,8)	/* a[j+1] = key */

	incq	%rcx			/* i = i + 1 */
	cmpq	$8, %rcx
	jne	.Li			/* i = 1 .. 7 */

	addq	$64, %rsi		/* advance to the next group */
	decq	%rdi
	jmp	.Lgroup

.Ldone:
	ret
	.size	sort8, .-sort8

	.section	.note.GNU-stack,"",@progbits
