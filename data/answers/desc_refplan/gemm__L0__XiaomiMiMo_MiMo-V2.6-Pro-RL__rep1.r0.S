/*
 * void gemm(long ni, long nj, long nk,
 *          double alpha, double beta,
 *          double *C, const double *A, const double *B)
 *
 * C[i*nj+j] = beta * C[i*nj+j] + alpha * sum_k A[i*nk+k] * B[k*nj+j]
 * All matrices stored row-major.
 *
 * System V AMD64: rdi=ni, rsi=nj, rdx=nk, rcx=C, r8=A, r9=B,
 *                 xmm0=alpha, xmm1=beta
 */

	.text
	.globl	gemm
	.type	gemm, @function
gemm:
	pushq	%rbx			/* only callee-saved register we use */

	/*
	 * Register allocation:
	 *   rdi = remaining rows of C
	 *   rsi = nj
	 *   rdx = nk
	 *   rcx = pointer to the current row of C
	 *   r8  = pointer to the current row of A
	 *   r9  = B (base, used to restart the B row pointer)
	 *   r10 = pointer to the current row of B
	 *   r11 = k
	 *   rax = column index j
	 *   rbx = nj & -4 (end of the vectorized part)
	 *   xmm0 = alpha, xmm1 = beta, ymm5 = beta broadcast
	 *   ymm2 = broadcast of alpha*A[i][k]; ymm3..6 temporaries
	 */

	movq	%rsi, %rbx
	andq	$-4, %rbx		/* rbx = 4*(nj/4) */

	vbroadcastsd	%xmm1, %ymm5	/* ymm5 = beta in all 4 lanes */

	/* ---------------- row loop ---------------- */
.Lrow:
	/* ----- C[i][*] *= beta ----- */
	xorl	%eax, %eax		/* j = 0 */
	testq	%rbx, %rbx
	je	.Lbeta_scalar
.Lbeta_vec:
	vmovupd	(%rcx,%rax,8), %ymm6
	vmulpd	%ymm5, %ymm6, %ymm6
	vmovupd	%ymm6, (%rcx,%rax,8)
	addq	$4, %rax
	cmpq	%rbx, %rax
	jb	.Lbeta_vec
.Lbeta_scalar:
	cmpq	%rsi, %rax
	jae	.Lbeta_done
.Lbeta_s:
	vmovsd	(%rcx,%rax,8), %xmm6
	vmulsd	%xmm1, %xmm6, %xmm6
	vmovsd	%xmm6, (%rcx,%rax,8)
	incq	%rax
	cmpq	%rsi, %rax
	jb	.Lbeta_s
.Lbeta_done:

	/* ----- accumulate: C[i][*] += alpha*A[i][k]*B[k][*] ----- */
	movq	%r9, %r10		/* r10 = &B[0][0] */
	xorl	%r11d, %r11d		/* k = 0 */

.Lk_loop:
	/* s = alpha * A[i][k], broadcast over 4 lanes of ymm2 */
	vmovsd	(%r8,%r11,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vbroadcastsd	%xmm2, %ymm2

	/* vector columns j = 0 .. rbx-1 */
	xorl	%eax, %eax
	testq	%rbx, %rbx
	je	.Lk_scalar
.Lk_vec:
	vmovupd	(%rcx,%rax,8), %ymm3
	vmovupd	(%r10,%rax,8), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm3, %ymm4, %ymm3
	vmovupd	%ymm3, (%rcx,%rax,8)
	addq	$4, %rax
	cmpq	%rbx, %rax
	jb	.Lk_vec

	/* remaining scalar columns */
.Lk_scalar:
	cmpq	%rsi, %rax
	jae	.Lk_next
.Lk_s:
	vmovsd	(%r10,%rax,8), %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4
	vmovsd	(%rcx,%rax,8), %xmm3
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	%xmm3, (%rcx,%rax,8)
	incq	%rax
	cmpq	%rsi, %rax
	jb	.Lk_s

.Lk_next:
	leaq	(%r10,%rsi,8), %r10	/* r10 += 8*nj : next row of B */
	incq	%r11			/* ++k */
	cmpq	%rdx, %r11
	jb	.Lk_loop

	/* ----- next row of C and of A ----- */
	leaq	(%rcx,%rsi,8), %rcx	/* rcx += 8*nj */
	leaq	(%r8,%rdx,8), %r8	/* r8  += 8*nk */
	decq	%rdi			/* --remaining rows */
	jne	.Lrow

	vzeroupper
	popq	%rbx
	ret

	.size	gemm, .-gemm

	.section	.note.GNU-stack,"",@progbits
