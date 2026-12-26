/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *   n   -> %rdi
 *   sorted -> %rsi
 *   q   -> %rdx
 *   keys -> %rcx
 *   idx  -> %r8
 */
	.text
	.globl	lower_bound
	.type	lower_bound, @function

lower_bound:
	/* Save callee-saved registers we will use */
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Load initial arguments */
	movq	%rdi, %r12		/* n */
	movq	%rsi, %r13		/* sorted */
	movq	%rdx, %r14		/* q */
	movq	%rcx, %r15		/* keys */
	movq	%r8,  %rbx		/* idx */

	/* Outer loop over q keys */
	xorl	%ebp, %ebp		/* i = 0 */
.Lkey_loop:
	cmpq	%r14, %rbp
	jge	.Ldone

	/* Load current key */
	movq	(%r15,%rbp,8), %rax	/* key */ 

	/* Standard binary search on sorted[0..n-1] for lower bound */
	movl	$0, %esi		/* low = 0 */
	movq	%r12, %rdi		/* high = n */

.Lbin_loop:
	cmpq	%rdi, %rsi
	jge	.Lfound			/* low >= high -> done */

	/* mid = low + (high - low) / 2 */
	movq	%rdi, %rdx
	subq	%rsi, %rdx
	shrq	%rdx
	addq	%rsi, %rdx		/* rdx = mid */

	/* compare sorted[mid] vs key */
	movq	(%r13,%rdx,8), %rcx
	cmpq	%rax, %rcx
	jl	.Lless			/* sorted[mid] < key */
	/* else: sorted[mid] >= key -> high = mid */
	movq	%rdx, %rdi
	jmp	.Lbin_loop

.Lless:
	/* sorted[mid] < key -> low = mid + 1 */
	incq	%rdx
	movq	%rdx, %rsi
	jmp	.Lbin_loop

.Lfound:
	/* result index = low (which is in %rsi) */
	movq	%rsi, (%rbx,%rbp,8)

	/* next index */
	incq	%rbp
	jmp	.Lkey_loop

.Ldone:
	/* restore callee-saved regs and return */
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	lower_bound, .-lower_bound
