/* void prefix_sum(long n, const long *a, long *out)
 *
 * System V calling convention:
 *   rdi = n (number of elements, n >= 1)
 *   rsi = a (input array)
 *   rdx = out (output array, no overlap with a)
 *
 * Registers used:
 *   rcx = index i
 *   rax = running sum s
 *
 * Only caller-saved registers are touched; no stack usage.
 * Inclusive prefix sum: out[i] = a[0] + a[1] + ... + a[i].
 * 64-bit addition wraps on overflow (two's complement), matching C
 * semantics for this purely pointer/integer computation.
 */

	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	xorl	%eax, %eax		/* s = 0                     */
	xorl	%ecx, %ecx		/* i = 0                     */
	testq	%rdi, %rdi		/* guard (spec says n >= 1)  */
	je	.Ldone
.Lloop:
	addq	(%rsi,%rcx,8), %rax	/* s += a[i]                 */
	movq	%rax, (%rdx,%rcx,8)	/* out[i] = s                */
	incq	%rcx			/* i++                       */
	cmpq	%rdi, %rcx
	jb	.Lloop			/* while (i < n)             */
.Ldone:
	ret
	.size	prefix_sum, .-prefix_sum

	.section .note.GNU-stack,"",@progbits
