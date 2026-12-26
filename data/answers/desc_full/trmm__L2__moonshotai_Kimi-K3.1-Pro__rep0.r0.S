	.text
	.globl	trmm
	.type	trmm, @function

/*
 * void trmm(long m, long n, double alpha,
 *           const double *A, double *B)
 *
 * B(row i) = alpha * (B(row i) +
 *             sum_{k=i+1}^{m-1} A[k*m+i] * B(row k))
 *
 * Rows are produced in increasing order of i.  Thus every source row
 * needed by an iteration is still unmodified.
 */
trmm:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rsi, %rbx		/* n */
	movq	%rsi, %r12
	shlq	$3, %r12		/* size of a B row in bytes */

	movq	%rdi, %r13
	shlq	$3, %r13		/* A row stride in bytes */

	movq	%rcx, %r14		/* current output row of B */
	leaq	(%rdx,%r13), %r15	/* &A[m] = &A[1*m+0] */

	/* Both lanes of xmm6 contain alpha. */
	movapd	%xmm0, %xmm6
	unpcklpd %xmm6, %xmm6

.Louter:
	movq	%rdi, %r11
	decq	%r11			/* number of source rows: m-i-1 */
	jz	.Lscale_row

	movq	%r15, %rax		/* current A coefficient */
	leaq	(%r14,%r12), %r10	/* current source row of B */

.Lsource_row:
	movsd	(%rax), %xmm1
	unpcklpd %xmm1, %xmm1		/* replicate A[k*m+i] */

	xorl	%r8d, %r8d		/* byte offset within the rows */
	movq	%rbx, %r9		/* columns remaining */

.Laccumulate_pairs:
	cmpq	$2, %r9
	jb	.Laccumulate_tail

	movupd	(%r14,%r8), %xmm2
	movupd	(%r10,%r8), %xmm3
	mulpd	%xmm1, %xmm3
	addpd	%xmm3, %xmm2
	movupd	%xmm2, (%r14,%r8)

	addq	$16, %r8
	subq	$2, %r9
	jmp	.Laccumulate_pairs

.Laccumulate_tail:
	testq	%r9, %r9
	jz	.Laccumulate_done

	movsd	(%r14,%r8), %xmm2
	movsd	(%r10,%r8), %xmm3
	mulsd	%xmm1, %xmm3
	addsd	%xmm3, %xmm2
	movsd	%xmm2, (%r14,%r8)

.Laccumulate_done:
	addq	%r13, %rax		/* next row of A, same column */
	addq	%r12, %r10		/* next row of B */
	decq	%r11
	jnz	.Lsource_row

.Lscale_row:
	xorl	%r8d, %r8d
	movq	%rbx, %r9

.Lscale_pairs:
	cmpq	$2, %r9
	jb	.Lscale_tail

	movupd	(%r14,%r8), %xmm2
	mulpd	%xmm6, %xmm2
	movupd	%xmm2, (%r14,%r8)

	addq	$16, %r8
	subq	$2, %r9
	jmp	.Lscale_pairs

.Lscale_tail:
	testq	%r9, %r9
	jz	.Lrow_done

	movsd	(%r14,%r8), %xmm2
	mulsd	%xmm6, %xmm2
	movsd	%xmm2, (%r14,%r8)

.Lrow_done:
	addq	%r12, %r14		/* next output row of B */

	/*
	 * The first coefficient for output row i+1 is
	 * A[(i+2)*m + (i+1)], (m+1) doubles after the previous one.
	 */
	addq	%r13, %r15
	addq	$8, %r15

	decq	%rdi
	jnz	.Louter

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	trmm, .-trmm
	.section	.note.GNU-stack,"",@progbits
