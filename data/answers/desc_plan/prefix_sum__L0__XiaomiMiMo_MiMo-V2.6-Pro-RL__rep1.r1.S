/* prefix_sum(long n, const long *a, long *out) — x86-64 Linux, GNU assembler (AT&T)
 *
 *   long s = 0;
 *   for (long i = 0; i < n; i++) { s += a[i]; out[i] = s; }
 *
 * Implementation:
 *   The running sum lives in %rax the whole time.  The array is streamed in
 *   8-element blocks (a fully unrolled main loop, 8 add/store pairs with no
 *   loop bookkeeping in between) and finished with one residual element at a
 *   time (n % 8 elements).  Exactly n stores are performed, always in
 *   increasing order of i, so the routine is safe even under aliasing
 *   constraints (the specification guarantees a and out do not overlap).
 *
 * Only general-purpose registers are used (%rax, %rcx, %rdi; %rsi and %rdx
 * walk the two arrays).  No callee-saved register, no SIMD state, no stack,
 * no calls: the function is a true leaf, so nothing needs to be saved or
 * restored and there is no ABI or feature-detection subtlety at all.
 */

	.text
	.globl	prefix_sum
	.type	prefix_sum, @function

	.p2align 4
prefix_sum:
	/* System V arguments: %rdi = n, %rsi = a, %rdx = out   */
	xorl	%eax, %eax		/* s = 0                    */
	testq	%rdi, %rdi
	jle	.Ldone			/* n <= 0: nothing to do    */

	movq	%rdi, %rcx
	andq	$7, %rdi		/* rdi = n % 8  (tail)      */
	shrq	$3, %rcx		/* rcx = n / 8  (blocks)    */
	jz	.Ltail			/* n < 8: all in the tail   */

	.p2align 4
.Lmain:
	addq	(%rsi), %rax
	movq	%rax, (%rdx)
	addq	8(%rsi), %rax
	movq	%rax, 8(%rdx)
	addq	16(%rsi), %rax
	movq	%rax, 16(%rdx)
	addq	24(%rsi), %rax
	movq	%rax, 24(%rdx)
	addq	32(%rsi), %rax
	movq	%rax, 32(%rdx)
	addq	40(%rsi), %rax
	movq	%rax, 40(%rdx)
	addq	48(%rsi), %rax
	movq	%rax, 48(%rdx)
	addq	56(%rsi), %rax
	movq	%rax, 56(%rdx)
	addq	$64, %rsi
	addq	$64, %rdx
	decq	%rcx
	jne	.Lmain

.Ltail:
	testq	%rdi, %rdi
	je	.Ldone
.Ltail_loop:
	addq	(%rsi), %rax
	movq	%rax, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jne	.Ltail_loop

.Ldone:
	ret

	.size	prefix_sum, .-prefix_sum
	.section	.note.GNU-stack,"",@progbits
