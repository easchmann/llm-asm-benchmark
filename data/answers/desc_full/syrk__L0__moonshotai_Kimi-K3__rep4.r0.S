/* void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A)
 *
 * System V AMD64 argument mapping:
 *   rdi = n, rsi = m, rdx = C, rcx = A, xmm0 = alpha, xmm1 = beta
 *
 * C (n x n) and A (n x m) are row-major.  Only the lower triangle of C
 * (j <= i) is touched.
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

	lea	(%rsi,8), %rbx		/* rbx = m * 8  (row stride of A, bytes) */
	movaps	%xmm1, %xmm4
	unpcklpd %xmm4, %xmm4		/* xmm4 = [beta, beta] for paired scaling */

	xor	%r8d, %r8d		/* r8 = i */
i_loop:
	cmp	%r8, %rdi
	jge	i_done

	/* r12 = C + i*n (element pointer to start of C row i) */
	mov	%r8, %rax
	imul	%rdi, %rax
	lea	(%rdx,%rax,8), %r12

	/* r13 = A + i*m (element pointer to start of A row i) */
	mov	%r8, %rax
	imul	%rsi, %rax
	lea	(%rcx,%rax,8), %r13

	/* ---- scale C[i][0..i] by beta ---- */
	xor	%r9d, %r9d		/* r9 = j */
scale_vec:
	lea	1(%r9), %rax
	cmp	%rax, %r8		/* need j+1 <= i for a pair */
	jg	scale_scalar
	movupd	(%r12,%r9,8), %xmm5
	mulpd	%xmm4, %xmm5
	movups	%xmm5, (%r12,%r9,8)
	add	$2, %r9
	jmp	scale_vec
scale_scalar:
	cmp	%r9, %r8
	jg	scale_done
	movsd	(%r12,%r9,8), %xmm5
	mulsd	%xmm1, %xmm5
	movsd	%xmm5, (%r12,%r9,8)
	inc	%r9
	jmp	scale_scalar
scale_done:

	/* ---- rank-m update of row i of C ---- */
	xor	%r14d, %r14d		/* r14 = k */
k_loop:
	cmp	%r14, %rsi
	jge	k_done

	movsd	(%r13,%r14,8), %xmm2
	mulsd	%xmm0, %xmm2		/* xmm2 = alpha * A[i][k] */

	lea	(%rcx,%r14,8), %r10	/* r10 = &A[0][k]; walks down column k */
	xor	%r15d, %r15d		/* r15 = j */
j_loop:
	movsd	(%r10), %xmm3		/* A[j][k] */
	mulsd	%xmm2, %xmm3		/* alpha*A[i][k]*A[j][k] */
	addsd	(%r12,%r15,8), %xmm3
	movsd	%xmm3, (%r12,%r15,8)	/* C[i][j] += ... */
	add	%rbx, %r10		/* advance to next row of A */
	inc	%r15
	cmp	%r15, %r8
	jle	j_loop			/* j <= i */

	inc	%r14
	jmp	k_loop
k_done:
	inc	%r8
	jmp	i_loop

i_done:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret
	.size	syrk, .-syrk
	.section	.note.GNU-stack,"",@progbits
