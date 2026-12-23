	.text
	.globl	lower_bound
	.type	lower_bound, @function

/* void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * stack frame:
 *   0(%rsp)  = v0   = sorted[n-p]
 *   8(%rsp)  = nmp  = n - p
 *  16(%rsp)  = L    = floor(log2(n))      (number of halving levels)
 *  24(%rsp)  = p    = 1 << L
 *  32(%rsp)  = keys + 8*(q & ~7)          (end of the 8-wide blocks)
 *  40(%rsp)  = q & 7                      (scalar tail count)
 */
lower_bound:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$48, %rsp

	bsrq	%rdi, %rax		/* n >= 1, so bsr is defined */
	movq	%rax, 16(%rsp)		/* L */
	xorl	%r9d, %r9d
	btsq	%rax, %r9		/* p = 1 << L  (bit_floor(n)) */
	movq	%r9, 24(%rsp)
	movq	%rdi, %rax
	subq	%r9, %rax		/* nmp = n - p, 0 <= nmp <= p */
	movq	%rax, 8(%rsp)
	movq	(%rsi,%rax,8), %rax	/* v0 = sorted[nmp] */
	movq	%rax, (%rsp)

	movq	%rdx, %rax
	andq	$-8, %rax
	leaq	(%rcx,%rax,8), %r10
	movq	%r10, 32(%rsp)		/* keys_end8 */
	andq	$7, %rdx
	movq	%rdx, 40(%rsp)		/* tail count */

	cmpq	%rcx, %r10
	je	.Ltail

/* ---------------- 8 queries at a time ---------------- */
	.p2align 4
.Lblk8:
	movq	(%rsp), %rax		/* v0 */
	xorl	%r10d, %r10d
	xorl	%r11d, %r11d
	xorl	%r12d, %r12d
	xorl	%r13d, %r13d
	xorl	%r14d, %r14d
	xorl	%r15d, %r15d
	xorl	%ebx, %ebx
	xorl	%ebp, %ebp

	cmpq	0(%rcx), %rax		/* v0 - key0 */
	cmovl	8(%rsp), %r10		/* if v0 < key0: pos = nmp */
	cmpq	8(%rcx), %rax
	cmovl	8(%rsp), %r11
	cmpq	16(%rcx), %rax
	cmovl	8(%rsp), %r12
	cmpq	24(%rcx), %rax
	cmovl	8(%rsp), %r13
	cmpq	32(%rcx), %rax
	cmovl	8(%rsp), %r14
	cmpq	40(%rcx), %rax
	cmovl	8(%rsp), %r15
	cmpq	48(%rcx), %rax
	cmovl	8(%rsp), %rbx
	cmpq	56(%rcx), %rax
	cmovl	8(%rsp), %rbp

	movq	24(%rsp), %r9		/* p */
	movq	16(%rsp), %rdi		/* level counter L */
	testq	%rdi, %rdi
	je	.Lfin8

	.p2align 4
.Llev8:
	shrq	$1, %r9			/* h = p/2 */

	leaq	(%r10,%r9), %rax
	movq	(%rsi,%rax,8), %rdx
	cmpq	0(%rcx), %rdx
	cmovl	%rax, %r10

	leaq	(%r11,%r9), %rax
	movq	(%rsi,%rax,8), %rdx
	cmpq	8(%rcx), %rdx
	cmovl	%rax, %r11

	leaq	(%r12,%r9), %rax
	movq	(%rsi,%rax,8), %rdx
	cmpq	16(%rcx), %rdx
	cmovl	%rax, %r12

	leaq	(%r13,%r9), %rax
	movq	(%rsi,%rax,8), %rdx
	cmpq	24(%rcx), %rdx
	cmovl	%rax, %r13

	leaq	(%r14,%r9), %rax
	movq	(%rsi,%rax,8), %rdx
	cmpq	32(%rcx), %rdx
	cmovl	%rax, %r14

	leaq	(%r15,%r9), %rax
	movq	(%rsi,%rax,8), %rdx
	cmpq	40(%rcx), %rdx
	cmovl	%rax, %r15

	leaq	(%rbx,%r9), %rax
	movq	(%rsi,%rax,8), %rdx
	cmpq	48(%rcx), %rdx
	cmovl	%rax, %rbx

	leaq	(%rbp,%r9), %rax
	movq	(%rsi,%rax,8), %rdx
	cmpq	56(%rcx), %rdx
	cmovl	%rax, %rbp

	decq	%rdi
	jne	.Llev8

.Lfin8:
	/* result = pos + (sorted[pos] < key) ; pos <= n-1 here */
	leaq	1(%r10), %rax
	movq	(%rsi,%r10,8), %rdx
	cmpq	0(%rcx), %rdx
	cmovl	%rax, %r10
	movq	%r10, 0(%r8)

	leaq	1(%r11), %rax
	movq	(%rsi,%r11,8), %rdx
	cmpq	8(%rcx), %rdx
	cmovl	%rax, %r11
	movq	%r11, 8(%r8)

	leaq	1(%r12), %rax
	movq	(%rsi,%r12,8), %rdx
	cmpq	16(%rcx), %rdx
	cmovl	%rax, %r12
	movq	%r12, 16(%r8)

	leaq	1(%r13), %rax
	movq	(%rsi,%r13,8), %rdx
	cmpq	24(%rcx), %rdx
	cmovl	%rax, %r13
	movq	%r13, 24(%r8)

	leaq	1(%r14), %rax
	movq	(%rsi,%r14,8), %rdx
	cmpq	32(%rcx), %rdx
	cmovl	%rax, %r14
	movq	%r14, 32(%r8)

	leaq	1(%r15), %rax
	movq	(%rsi,%r15,8), %rdx
	cmpq	40(%rcx), %rdx
	cmovl	%rax, %r15
	movq	%r15, 40(%r8)

	leaq	1(%rbx), %rax
	movq	(%rsi,%rbx,8), %rdx
	cmpq	48(%rcx), %rdx
	cmovl	%rax, %rbx
	movq	%rbx, 48(%r8)

	leaq	1(%rbp), %rax
	movq	(%rsi,%rbp,8), %rdx
	cmpq	56(%rcx), %rdx
	cmovl	%rax, %rbp
	movq	%rbp, 56(%r8)

	addq	$64, %rcx
	addq	$64, %r8
	cmpq	%rcx, 32(%rsp)
	jne	.Lblk8

/* ---------------- scalar tail (q & 7 queries) ---------------- */
.Ltail:
	movq	40(%rsp), %rdx
	testq	%rdx, %rdx
	je	.Ldone

	.p2align 4
.Lone:
	movq	(%rcx), %r14		/* key */
	addq	$8, %rcx
	movq	(%rsp), %rax		/* v0 */
	xorl	%r10d, %r10d
	cmpq	%r14, %rax
	cmovl	8(%rsp), %r10		/* pos = (v0 < key) ? nmp : 0 */

	movq	24(%rsp), %r9
	movq	16(%rsp), %rdi
	testq	%rdi, %rdi
	je	.Lfin1

	.p2align 4
.Llev1:
	shrq	$1, %r9
	leaq	(%r10,%r9), %rax
	cmpq	%r14, (%rsi,%rax,8)
	cmovl	%rax, %r10
	decq	%rdi
	jne	.Llev1

.Lfin1:
	leaq	1(%r10), %rax
	cmpq	%r14, (%rsi,%r10,8)
	cmovl	%rax, %r10
	movq	%r10, (%r8)
	addq	$8, %r8
	decq	%rdx
	jne	.Lone

.Ldone:
	addq	$48, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	lower_bound, .-lower_bound

	.section	.note.GNU-stack,"",@progbits
