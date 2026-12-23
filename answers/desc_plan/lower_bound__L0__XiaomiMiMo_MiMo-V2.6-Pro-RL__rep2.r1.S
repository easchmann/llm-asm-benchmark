/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx);
 *
 * x86-64 Linux, System V AMD64 ABI, AT&T syntax.
 *
 * Exact implementation of the C code's textbook binary search:
 *
 *   for (t = 0; t < q; t++) {
 *       long lo = 0, hi = n;
 *       while (lo < hi) {
 *           long mid = lo + (hi - lo) / 2;
 *           if (sorted[mid] < keys[t]) lo = mid + 1; else hi = mid;
 *       }
 *       idx[t] = lo;
 *   }
 *
 * Fix vs. the plan of record: no SIMD at all.  The AVX2 attempt died with
 * SIGILL before the first query even ran (the vector constant setup runs
 * before any size is even looked at), i.e. this environment cannot execute
 * VEX-encoded instructions.  The whole body therefore uses only baseline
 * integer instructions, which are guaranteed to exist on every x86-64 CPU.
 *
 * Register map after the prologue:
 *   r12 = sorted, r13 = keys cursor, r14 = idx cursor, r15 = n,
 *   rdx = remaining query count
 *   inner search: rax = key, rcx = lo, rbx = hi, rsi = mid,
 *                 r10 = mid + 1, r11 = sorted[mid]   (scratch, no calls made)
 *
 * mid is computed as lo + (hi - lo) / 2, never as (lo + hi) / 2, so no
 * intermediate can ever overflow for any n representable in a long; lo and
 * hi stay in [0, n], therefore 0 <= mid <= n - 1 inside the loop and the
 * only access out of the loop body is the store of lo into idx[t].
 */

	.text
	.globl	lower_bound
	.type	lower_bound, @function
	.p2align 4
lower_bound:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rsi, %r12		/* r12 = sorted              */
	movq	%rcx, %r13		/* r13 = keys   (cursor)     */
	movq	%r8,  %r14		/* r14 = idx    (cursor)     */
	movq	%rdi, %r15		/* r15 = n                   */

	testq	%rdx, %rdx		/* q == 0 -> nothing to do   */
	je	.Ldone

	.p2align 4
.Lquery:
	movq	(%r13), %rax		/* rax = keys[t]             */
	xorl	%ecx, %ecx		/* rcx = lo = 0              */
	movq	%r15, %rbx		/* rbx = hi = n              */
	jmp	.Lcheck

	.p2align 4
.Lbisect:
	movq	%rbx, %rsi
	subq	%rcx, %rsi
	shrq	$1, %rsi
	leaq	(%rcx,%rsi), %rsi	/* mid = lo + (hi - lo) / 2 */

	movq	(%r12,%rsi,8), %r11	/* v = sorted[mid]           */
	leaq	1(%rsi), %r10		/* mid + 1                   */
	cmpq	%rax, %r11		/* v - key  (signed)         */
	cmovl	%r10, %rcx		/* v <  key : lo = mid + 1   */
	cmovge	%rsi, %rbx		/* v >= key : hi = mid       */
.Lcheck:
	cmpq	%rcx, %rbx		/* while (lo < hi)           */
	ja	.Lbisect

	movq	%rcx, (%r14)		/* idx[t] = lo               */
	addq	$8, %r13
	addq	$8, %r14
	subq	$1, %rdx
	jnz	.Lquery

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	lower_bound, .-lower_bound
	.section	.note.GNU-stack,"",@progbits
