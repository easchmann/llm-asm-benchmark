/*
 * lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * For every key the position of the first element of sorted[] which is not
 * smaller than the key is stored in the matching slot of idx[] (or n if no
 * such element exists).
 *
 * System V AMD64 ABI:
 *   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * Algorithm (per key):
 *   lo = 0, hi = n - 1          // the answer lies in [lo, hi + 1]
 *   repeat floor(log2 n) + 1 times:
 *       m = (lo + hi) >> 1
 *       if (sorted[m] < key) lo = m + 1; else hi = m;
 *   result = lo
 *
 * Invariants:
 *   0 <= lo <= n, 0 <= hi <= n-1  ->  0 <= m <= n-1, every load is valid.
 *   lo and hi only move towards each other; once lo equals the correct
 *   answer it can never change again, so a fixed number of rounds
 *   (floor(log2 n) + 1 rounds is always enough, extra rounds are harmless)
 *   is safe and branch free in the inner loop.
 *
 * Four independent searches (four keys) are interleaved inside one round so
 * that the latency chain of one search is hidden by the work of the other
 * three; this also gives the memory system up to four outstanding misses.
 * The remaining 0..3 keys are handled by a scalar copy of the same loop.
 */

	.text
	.globl	lower_bound
	.type	lower_bound, @function
lower_bound:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$16, %rsp		/*  (%rsp) = rounds, 8(%rsp) = n-1 */

	/* rounds = floor(log2(n)) + 1   (n >= 1) */
	movq	%rdi, %rax
	bsrq	%rax, %rax
	incq	%rax
	movq	%rax, (%rsp)

	/* hi bound of the search interval */
	leaq	-1(%rdi), %rax
	movq	%rax, 8(%rsp)

	movq	%rcx, %rdi		/* keys pointer (walks forward) */
	movq	%r8, %rbp		/* idx  pointer (walks forward) */
	movq	%rdx, %r12		/* number of keys not yet done */

	.p2align 4
.Lmain:
	cmpq	$4, %r12
	jb	.Ltail
	subq	$4, %r12

	/* start four searches with lo = 0, hi = n-1 */
	xorl	%ebx, %ebx
	xorl	%r13d, %r13d
	xorl	%r14d, %r14d
	xorl	%r15d, %r15d
	movq	8(%rsp), %r8
	movq	%r8, %r9
	movq	%r8, %r10
	movq	%r8, %r11
	movq	(%rsp), %rcx

	.p2align 4
.Lround:
	/* key 0 : lo = %rbx, hi = %r8 */
	leaq	(%rbx, %r8), %rax
	shrq	$1, %rax
	movq	(%rsi, %rax, 8), %rdx
	cmpq	(%rdi), %rdx
	leaq	1(%rax), %rdx
	cmovl	%rdx, %rbx
	cmovge	%rax, %r8

	/* key 1 : lo = %r13, hi = %r9 */
	leaq	(%r13, %r9), %rax
	shrq	$1, %rax
	movq	(%rsi, %rax, 8), %rdx
	cmpq	8(%rdi), %rdx
	leaq	1(%rax), %rdx
	cmovl	%rdx, %r13
	cmovge	%rax, %r9

	/* key 2 : lo = %r14, hi = %r10 */
	leaq	(%r14, %r10), %rax
	shrq	$1, %rax
	movq	(%rsi, %rax, 8), %rdx
	cmpq	16(%rdi), %rdx
	leaq	1(%rax), %rdx
	cmovl	%rdx, %r14
	cmovge	%rax, %r10

	/* key 3 : lo = %r15, hi = %r11 */
	leaq	(%r15, %r11), %rax
	shrq	$1, %rax
	movq	(%rsi, %rax, 8), %rdx
	cmpq	24(%rdi), %rdx
	leaq	1(%rax), %rdx
	cmovl	%rdx, %r15
	cmovge	%rax, %r11

	decq	%rcx
	jnz	.Lround

	movq	%rbx, 0(%rbp)
	movq	%r13, 8(%rbp)
	movq	%r14, 16(%rbp)
	movq	%r15, 24(%rbp)

	addq	$32, %rdi
	addq	$32, %rbp
	jmp	.Lmain

	.p2align 4
.Ltail:
	testq	%r12, %r12
	jz	.Ldone

	xorl	%ebx, %ebx		/* lo = 0 */
	movq	8(%rsp), %r8		/* hi = n-1 */
	movq	(%rsp), %rcx		/* rounds */
	movq	(%rdi), %r13		/* key */

	.p2align 4
.Ltailloop:
	leaq	(%rbx, %r8), %rax
	shrq	$1, %rax
	movq	(%rsi, %rax, 8), %rdx
	cmpq	%r13, %rdx
	leaq	1(%rax), %rdx
	cmovl	%rdx, %rbx
	cmovge	%rax, %r8
	decq	%rcx
	jnz	.Ltailloop

	movq	%rbx, (%rbp)
	addq	$8, %rdi
	addq	$8, %rbp
	decq	%r12
	jnz	.Ltail

.Ldone:
	addq	$16, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	lower_bound, .-lower_bound

	.section	.note.GNU-stack,"",@progbits
