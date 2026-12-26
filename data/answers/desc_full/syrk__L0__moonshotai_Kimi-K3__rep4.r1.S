/*
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A)
 *
 * System V AMD64 argument registers:
 *   rdi  = n
 *   rsi  = m
 *   xmm0 = alpha
 *   xmm1 = beta
 *   rdx  = C
 *   rcx  = A
 *
 * C is n x n, A is n x m, both row-major: element (r,c) of a matrix with
 * cols columns is at index r*cols + c.  Only the lower triangle of C
 * (j <= i) is touched; the strict upper triangle is left unchanged.
 *
 * Register use:
 *   r8  = i
 *   r9  = j (scale loop)
 *   r12 = &C[i*n]   (start of C row i)
 *   r13 = &A[i*m]   (start of A row i)
 *   r14 = k
 *   r15 = j (update loop)
 *   r10 = walking pointer down column k of A: &A[j*m + k]
 *   rbx = m*8       (byte stride between consecutive A rows)
 */
	.text
	.globl	syrk
	.type	syrk, @function
syrk:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rsi, %rbx
	shl	$3, %rbx		/* rbx = m * 8 */

	xor	%r8d, %r8d		/* i = 0 */
.Li_loop:
	cmp	%rdi, %r8		/* i - n */
	jge	.Ldone			/* i >= n: done */

	/* r12 = C + i*n (start of C row i) */
	mov	%r8, %rax
	imul	%rdi, %rax		/* rax = i*n */
	lea	(%rdx,%rax,8), %r12

	/* r13 = A + i*m (start of A row i) */
	mov	%r8, %rax
	imul	%rsi, %rax		/* rax = i*m */
	lea	(%rcx,%rax,8), %r13

	/* --- C[i*n + j] *= beta for j = 0..i --- */
	xor	%r9d, %r9d		/* j = 0 */
.Lscale_loop:
	cmp	%r8, %r9		/* j - i */
	jg	.Lscale_done		/* j > i: done */
	movsd	(%r12,%r9,8), %xmm2
	mulsd	%xmm1, %xmm2		/* * beta */
	movsd	%xmm2, (%r12,%r9,8)
	inc	%r9
	jmp	.Lscale_loop
.Lscale_done:

	/* --- rank-m update: C[i*n + j] += alpha*A[i*m+k]*A[j*m+k]
	 *                    for k = 0..m-1, j = 0..i --- */
	xor	%r14d, %r14d		/* k = 0 */
.Lk_loop:
	cmp	%rsi, %r14		/* k - m */
	jge	.Lk_done		/* k >= m: done */

	movsd	(%r13,%r14,8), %xmm3	/* A[i*m + k] */
	mulsd	%xmm0, %xmm3		/* xmm3 = alpha * A[i*m + k] */

	lea	(%rcx,%r14,8), %r10	/* r10 = &A[0*m + k] */
	xor	%r15d, %r15d		/* j = 0 */
.Lj_loop:
	movsd	(%r10), %xmm4		/* A[j*m + k] */
	mulsd	%xmm3, %xmm4		/* alpha*A[i*m+k]*A[j*m+k] */
	addsd	(%r12,%r15,8), %xmm4	/* + C[i*n + j] */
	movsd	%xmm4, (%r12,%r15,8)
	add	%rbx, %r10		/* advance to A[(j+1)*m + k] */
	inc	%r15
	cmp	%r8, %r15		/* j - i */
	jle	.Lj_loop		/* j <= i: continue */

	inc	%r14
	jmp	.Lk_loop
.Lk_done:

	inc	%r8
	jmp	.Li_loop

.Ldone:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret
	.size	syrk, .-syrk
	.section	.note.GNU-stack,"",@progbits
