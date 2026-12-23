/* call-id: 359363
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 */
	.text
	.globl	lower_bound
	.type	lower_bound, @function

/* one branchless bisection step for one cursor.
 *   r9 = half*8 (byte offset), rbx/rbp = scratch
 *   if (base[half-1] < key) base += half;
 */
	.macro	LEVEL base, kx
	movq	\kx, %rbx			/* key                        */
	leaq	(\base,%r9,1), %rbp		/* candidate = &base[half]    */
	cmpq	-8(\base,%r9,1), %rbx		/* key > base[half-1] ?       */
	cmovg	%rbp, \base
	.endm

/* final step + store.  r9 = sorted, rax/rbx/rbp = scratch */
	.macro	FIN base, kx, off
	movq	\kx, %rbx			/* key                        */
	movq	\base, %rbp
	subq	%r9, %rbp
	sarq	$3, %rbp			/* i = base - sorted          */
	leaq	1(%rbp), %rax
	cmpq	(\base), %rbx			/* key > base[0] ?            */
	cmovg	%rax, %rbp
	movq	%rbp, \off(%r8)
	.endm

lower_bound:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %xmm8			/* n      (kept out of GPRs)  */
	movq	%rsi, %xmm9			/* sorted (kept out of GPRs)  */

	testq	%rdx, %rdx
	jle	.Ldone
	cmpq	$8, %rdx
	jl	.Ltail

/* ---------------- 8 keys at a time ---------------- */
	.p2align 4
.Lblock8:
	movq	0(%rcx), %xmm0
	movq	8(%rcx), %xmm1
	movq	16(%rcx), %xmm2
	movq	24(%rcx), %xmm3
	movq	32(%rcx), %xmm4
	movq	40(%rcx), %xmm5
	movq	48(%rcx), %xmm6
	movq	56(%rcx), %xmm7

	movq	%xmm9, %r10			/* 8 cursors = sorted         */
	movq	%r10, %r11
	movq	%r10, %r12
	movq	%r10, %r13
	movq	%r10, %r14
	movq	%r10, %r15
	movq	%r10, %rdi
	movq	%r10, %rsi

	movq	%xmm8, %rax			/* len = n                    */
	cmpq	$2, %rax
	jl	.Lfin8

	.p2align 4
.Llev8:
	movq	%rax, %r9
	shrq	$1, %r9				/* half = len >> 1            */
	subq	%r9, %rax			/* len -= half                */
	shlq	$3, %r9				/* half * 8                   */

	LEVEL	%r10, %xmm0
	LEVEL	%r11, %xmm1
	LEVEL	%r12, %xmm2
	LEVEL	%r13, %xmm3
	LEVEL	%r14, %xmm4
	LEVEL	%r15, %xmm5
	LEVEL	%rdi, %xmm6
	LEVEL	%rsi, %xmm7

	cmpq	$2, %rax
	jge	.Llev8

.Lfin8:
	movq	%xmm9, %r9			/* r9 = sorted                */
	FIN	%r10, %xmm0, 0
	FIN	%r11, %xmm1, 8
	FIN	%r12, %xmm2, 16
	FIN	%r13, %xmm3, 24
	FIN	%r14, %xmm4, 32
	FIN	%r15, %xmm5, 40
	FIN	%rdi, %xmm6, 48
	FIN	%rsi, %xmm7, 56

	addq	$64, %rcx
	addq	$64, %r8
	subq	$8, %rdx
	cmpq	$8, %rdx
	jge	.Lblock8

	testq	%rdx, %rdx
	jle	.Ldone

/* ---------------- scalar tail (q % 8) ---------------- */
	.p2align 4
.Ltail:
	movq	%xmm9, %r10			/* base = sorted              */
	movq	%xmm8, %rax			/* len  = n                   */
	movq	(%rcx), %rbx			/* key                        */
	cmpq	$2, %rax
	jl	.Ltfin
	.p2align 4
.Ltlev:
	movq	%rax, %r9
	shrq	$1, %r9
	subq	%r9, %rax
	shlq	$3, %r9
	leaq	(%r10,%r9,1), %rbp
	cmpq	-8(%r10,%r9,1), %rbx
	cmovg	%rbp, %r10
	cmpq	$2, %rax
	jge	.Ltlev
.Ltfin:
	movq	%xmm9, %r9
	movq	%r10, %rbp
	subq	%r9, %rbp
	sarq	$3, %rbp
	leaq	1(%rbp), %rax
	cmpq	(%r10), %rbx
	cmovg	%rax, %rbp
	movq	%rbp, (%r8)

	addq	$8, %rcx
	addq	$8, %r8
	decq	%rdx
	jne	.Ltail

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	lower_bound, .-lower_bound

	.section	.note.GNU-stack,"",@progbits
