/* popcount.S
 *
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * For i in [0, n): counts[i] = popcount(a[i])  (number of set bits in a[i])
 *
 * System V AMD64 calling convention:
 *   rdi = n, rsi = a, rdx = counts
 *
 * Uses the POPCNT instruction (SSE4.2-class scalar instruction, part of
 * the baseline x86-64 ISA extensions allowed here). A four-element
 * unrolled main loop keeps the memory pipeline busy, with a scalar
 * cleanup loop handling the 0..3 remaining elements.
 *
 * Assemble with: gcc -c popcount.S
 */

	.text
	.globl	popcount
	.type	popcount, @function
	.p2align 4
popcount:
	/* rdi = n, rsi = a, rdx = counts */
	movq	%rdi, %r8		/* r8  = n */
	movq	%rsi, %r9		/* r9  = a */
	movq	%rdx, %r10		/* r10 = counts */
	xorl	%eax, %eax		/* rax = i = 0 */

	/* ---- main loop: 4 elements per iteration ---- */
	.p2align 4
.Lloop4:
	leaq	4(%rax), %r11		/* r11 = i + 4 */
	cmpq	%r8, %r11
	ja	.Ltail			/* not enough for a full group */

	/* element i */
	movq	(%r9,%rax,8), %rcx
	popcntq	%rcx, %rcx
	movq	%rcx, (%r10,%rax,8)

	/* element i+1 */
	movq	8(%r9,%rax,8), %rcx
	popcntq	%rcx, %rcx
	movq	%rcx, 8(%r10,%rax,8)

	/* element i+2 */
	movq	16(%r9,%rax,8), %rcx
	popcntq	%rcx, %rcx
	movq	%rcx, 16(%r10,%rax,8)

	/* element i+3 */
	movq	24(%r9,%rax,8), %rcx
	popcntq	%rcx, %rcx
	movq	%rcx, 24(%r10,%rax,8)

	addq	$4, %rax
	jmp	.Lloop4

	/* ---- tail loop: remaining 0..3 elements ---- */
	.p2align 4
.Ltail:
	cmpq	%r8, %rax
	jae	.Ldone
	movq	(%r9,%rax,8), %rcx
	popcntq	%rcx, %rcx
	movq	%rcx, (%r10,%rax,8)
	incq	%rax
	jmp	.Ltail

.Ldone:
	ret
	.size	popcount, .-popcount

	.section .note.GNU-stack,"",@progbits
