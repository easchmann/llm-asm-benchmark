/* void mvt(long n, double *x1, double *x2, const double *y_1,
 *          const double *y_2, const double *A)
 *
 * System V AMD64 args:
 *   rdi = n
 *   rsi = x1
 *   rdx = x2
 *   rcx = y_1
 *   r8  = y_2
 *   r9  = A (row-major, n x n)
 */
	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	/* Save bases and precompute stride */
	mov	%rdi, %rbx		/* rbx = n (loop limit) */
	mov	%r9,  %r14		/* r14 = A base */
	mov	%rcx, %r13		/* r13 = y_1 base */
	mov	%r8,  %r15		/* r15 = y_2 base */
	mov	%rbx, %r12
	shl	$3, %r12		/* r12 = n*8 (row stride in bytes) */

	/* =========================================================
	 * First loop nest:
	 *   for i in 0..n-1:
	 *     x1[i] += sum_j A[i*n + j] * y_1[j]
	 * r9 walks the rows of A: starts at A, advances n*8 per i,
	 * and 8 bytes per j within a row.
	 * ========================================================= */
	xor	%r10d, %r10d		/* r10 = i = 0 */
.L1outer:
	movsd	(%rsi,%r10,8), %xmm0	/* xmm0 = x1[i] */
	mov	%r13, %rcx		/* rcx = &y_1[0] */
	mov	%rbx, %rax		/* rax = j counter = n */
.L1inner:
	movsd	(%rcx), %xmm1		/* xmm1 = y_1[j] */
	mulsd	(%r9),  %xmm1		/* xmm1 *= A[i*n + j] */
	addsd	%xmm1, %xmm0		/* xmm0 += xmm1 */
	add	$8, %rcx		/* next y_1 element */
	add	$8, %r9			/* next element in current row */
	dec	%rax
	jnz	.L1inner
	movsd	%xmm0, (%rsi,%r10,8)	/* store x1[i] */
	inc	%r10			/* i++ */
	cmp	%rbx, %r10
	jb	.L1outer

	/* =========================================================
	 * Second loop nest:
	 *   for i in 0..n-1:
	 *     x2[i] += sum_j A[j*n + i] * y_2[j]
	 * For each i the A elements accessed are A[j*n + i],
	 * byte address = A + i*8 + j*n*8, i.e. start at A + i*8
	 * and advance by the row stride n*8 per j.
	 * ========================================================= */
	xor	%r10d, %r10d		/* r10 = i = 0 */
.L2outer:
	lea	(%r14,%r10,8), %r9	/* r9 = &A[0*n + i] */
	mov	%r15, %r8		/* r8 = &y_2[0] */
	mov	%rbx, %rax		/* rax = j counter = n */
	movsd	(%rdx,%r10,8), %xmm0	/* xmm0 = x2[i] */
.L2inner:
	movsd	(%r8), %xmm1		/* xmm1 = y_2[j] */
	mulsd	(%r9), %xmm1		/* xmm1 *= A[j*n + i] */
	addsd	%xmm1, %xmm0		/* xmm0 += xmm1 */
	add	$8, %r8			/* next y_2 element */
	add	%r12, %r9		/* jump to same column in next row */
	dec	%rax
	jnz	.L2inner
	movsd	%xmm0, (%rdx,%r10,8)	/* store x2[i] */
	inc	%r10			/* i++ */
	cmp	%rbx, %r10
	jb	.L2outer

	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret

	.size	mvt, .-mvt
