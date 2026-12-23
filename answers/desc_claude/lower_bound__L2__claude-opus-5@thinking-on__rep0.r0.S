/* call-id: 563583
 *
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *
 *   idx[t] = min { i in [0,n] : i == n || sorted[i] >= keys[t] }
 *
 * Branchless binary search (cmov based).  The sequence of "len" values
 * visited by the search depends only on n, never on the key, so eight
 * independent queries can be driven through the search in lockstep; this
 * hides the ~5 cycle load latency of the dependent chain
 *      base -> address -> load -> cmp -> cmov -> base
 *
 * Invariant of the search (per query):
 *      answer is in [base, base+len]
 *   step: half = len>>1 (>=1 while len>1)
 *         if (sorted[base+half-1] < key) base += half;
 *         len -= half;
 *   end (len == 1): answer = base + (sorted[base] < key)
 *
 * Register use inside the 8-wide loop:
 *   rax  scratch
 *   rbx  sorted + 8*half - 8
 *   rcx  pointer to the 8 keys of the current block
 *   rdx,rsi,rdi,r8,r11,r12,r13,r14 : the 8 bases (as *byte* offsets)
 *   r9   len,  r10 half,  r15 sorted,  rbp queries left
 *   0(%rsp) = n,  8(%rsp) = current output pointer
 */

	.text
	.globl	lower_bound
	.type	lower_bound, @function
lower_bound:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$24, %rsp

	movq	%rdi, 0(%rsp)		/* n            */
	movq	%r8,  8(%rsp)		/* idx pointer  */
	movq	%rsi, %r15		/* sorted       */
	movq	%rdx, %rbp		/* queries left */

	cmpq	$8, %rbp
	jb	.Lrem

/* ---------------------------------------------------------------- */
/*  main loop: 8 queries at a time                                  */
/* ---------------------------------------------------------------- */
	.p2align 4
.Lblock:
	xor	%edx, %edx
	xor	%esi, %esi
	xor	%edi, %edi
	xor	%r8d, %r8d
	xor	%r11d, %r11d
	xor	%r12d, %r12d
	xor	%r13d, %r13d
	xor	%r14d, %r14d

	movq	0(%rsp), %r9		/* len = n */
	cmpq	$1, %r9
	jbe	.Lfinal8

	.p2align 4
.Lstep:
	movq	%r9, %r10
	shrq	$1, %r10		/* half = len >> 1   */
	subq	%r10, %r9		/* len -= half       */
	leaq	-8(%r15,%r10,8), %rbx	/* &sorted[half-1]   */

	movq	(%rbx,%rdx), %rax
	cmpq	0(%rcx), %rax
	leaq	(%rdx,%r10,8), %rax
	cmovl	%rax, %rdx

	movq	(%rbx,%rsi), %rax
	cmpq	8(%rcx), %rax
	leaq	(%rsi,%r10,8), %rax
	cmovl	%rax, %rsi

	movq	(%rbx,%rdi), %rax
	cmpq	16(%rcx), %rax
	leaq	(%rdi,%r10,8), %rax
	cmovl	%rax, %rdi

	movq	(%rbx,%r8), %rax
	cmpq	24(%rcx), %rax
	leaq	(%r8,%r10,8), %rax
	cmovl	%rax, %r8

	movq	(%rbx,%r11), %rax
	cmpq	32(%rcx), %rax
	leaq	(%r11,%r10,8), %rax
	cmovl	%rax, %r11

	movq	(%rbx,%r12), %rax
	cmpq	40(%rcx), %rax
	leaq	(%r12,%r10,8), %rax
	cmovl	%rax, %r12

	movq	(%rbx,%r13), %rax
	cmpq	48(%rcx), %rax
	leaq	(%r13,%r10,8), %rax
	cmovl	%rax, %r13

	movq	(%rbx,%r14), %rax
	cmpq	56(%rcx), %rax
	leaq	(%r14,%r10,8), %rax
	cmovl	%rax, %r14

	cmpq	$1, %r9
	ja	.Lstep

/* final correction + store, len == 1 here */
.Lfinal8:
	movq	8(%rsp), %r10		/* output pointer */
	xor	%ebx, %ebx

	shrq	$3, %rdx		/* byte offset -> index */
	movq	(%r15,%rdx,8), %rax
	cmpq	0(%rcx), %rax
	setl	%bl
	addq	%rbx, %rdx
	movq	%rdx, 0(%r10)

	shrq	$3, %rsi
	movq	(%r15,%rsi,8), %rax
	cmpq	8(%rcx), %rax
	setl	%bl
	addq	%rbx, %rsi
	movq	%rsi, 8(%r10)

	shrq	$3, %rdi
	movq	(%r15,%rdi,8), %rax
	cmpq	16(%rcx), %rax
	setl	%bl
	addq	%rbx, %rdi
	movq	%rdi, 16(%r10)

	shrq	$3, %r8
	movq	(%r15,%r8,8), %rax
	cmpq	24(%rcx), %rax
	setl	%bl
	addq	%rbx, %r8
	movq	%r8, 24(%r10)

	shrq	$3, %r11
	movq	(%r15,%r11,8), %rax
	cmpq	32(%rcx), %rax
	setl	%bl
	addq	%rbx, %r11
	movq	%r11, 32(%r10)

	shrq	$3, %r12
	movq	(%r15,%r12,8), %rax
	cmpq	40(%rcx), %rax
	setl	%bl
	addq	%rbx, %r12
	movq	%r12, 40(%r10)

	shrq	$3, %r13
	movq	(%r15,%r13,8), %rax
	cmpq	48(%rcx), %rax
	setl	%bl
	addq	%rbx, %r13
	movq	%r13, 48(%r10)

	shrq	$3, %r14
	movq	(%r15,%r14,8), %rax
	cmpq	56(%rcx), %rax
	setl	%bl
	addq	%rbx, %r14
	movq	%r14, 56(%r10)

	addq	$64, %rcx
	addq	$64, %r10
	movq	%r10, 8(%rsp)
	subq	$8, %rbp
	cmpq	$8, %rbp
	jae	.Lblock

/* ---------------------------------------------------------------- */
/*  tail: 0..7 remaining queries, one at a time                     */
/* ---------------------------------------------------------------- */
.Lrem:
	testq	%rbp, %rbp
	jz	.Lexit
	movq	8(%rsp), %r8

	.p2align 4
.Lscalar:
	movq	(%rcx), %r11		/* key  */
	xor	%edx, %edx		/* base (index) */
	movq	0(%rsp), %r9		/* len  */
	cmpq	$1, %r9
	jbe	.Lsfin

	.p2align 4
.Lsloop:
	movq	%r9, %r10
	shrq	$1, %r10		/* half */
	subq	%r10, %r9
	leaq	(%rdx,%r10), %rax	/* base + half */
	movq	-8(%r15,%rax,8), %rbx	/* sorted[base+half-1] */
	cmpq	%r11, %rbx
	cmovl	%rax, %rdx
	cmpq	$1, %r9
	ja	.Lsloop

.Lsfin:
	movq	(%r15,%rdx,8), %rbx
	xor	%eax, %eax
	cmpq	%r11, %rbx
	setl	%al
	addq	%rax, %rdx
	movq	%rdx, (%r8)

	addq	$8, %rcx
	addq	$8, %r8
	decq	%rbp
	jnz	.Lscalar

.Lexit:
	add	$24, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret

	.size	lower_bound, .-lower_bound
	.section	.note.GNU-stack,"",@progbits
