/*
 * gemm(long ni, long nj, long nk, double alpha, double beta,
 *      double *C, const double *A, const double *B)
 *
 * Row-major:
 *   C(ni x nj) <- beta * C + alpha * A(ni x nk) * B(nk x nj)
 *
 * System V AMD64 ABI:
 *   ni = rdi, nj = rsi, nk = rdx, alpha = xmm0, beta = xmm1,
 *   C = rcx, A = r8, B = r9
 */

	.text
	.globl	gemm
	.type	gemm, @function

	.p2align 4
gemm:
	pushq	%rbx			/* callee-saved */

	/* rbx = nj & ~3 : end of the vectorized part over columns */
	movq	%rsi, %rbx
	andq	$-4, %rbx

	/* ymm5 = beta broadcast to 4 lanes (used for the beta scaling) */
	vbroadcastsd	%xmm1, %ymm5

	/*
	 * rdi : rows of C still to do
	 * rcx : current row of C      (advances by 8*nj)
	 * r8  : current row of A      (advances by 8*nk)
	 * r10 : current row of B      (advances by 8*nj per k)
	 * r11 : k
	 * rax : column index j
	 */
.Lrow:
	testq	%rdi, %rdi
	jz	.Ldone

	/* ---------- C[i][:] <- beta * C[i][:] ---------- */
	xorl	%eax, %eax

	.p2align 4
.Lbeta_vec:
	cmpq	%rbx, %rax
	jae	.Lbeta_scalar
	vmovupd	(%rcx,%rax,8), %ymm3
	vmulpd	%ymm5, %ymm3, %ymm3
	vmovupd	%ymm3, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lbeta_vec

	.p2align 4
.Lbeta_scalar:
	cmpq	%rsi, %rax		/* j < nj ? */
	jae	.Lbeta_done
	vmovsd	(%rcx,%rax,8), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3	/* xmm1 = beta */
	vmovsd	%xmm3, (%rcx,%rax,8)
	addq	$1, %rax
	jmp	.Lbeta_scalar
.Lbeta_done:

	/* ---------- accumulate over k ---------- */
	movq	%r9, %r10		/* r10 = pointer to row k of B */
	xorl	%r11d, %r11d		/* k = 0 */

	.p2align 4
.Lk:
	cmpq	%rdx, %r11		/* k < nk ? */
	jae	.Lk_done

	/* s = alpha * A[i][k], broadcast to ymm2 */
	vmovsd	(%r8,%r11,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2	/* xmm0 = alpha */
	vbroadcastsd	%xmm2, %ymm2

	xorl	%eax, %eax

	.p2align 4
.Lacc_vec:
	cmpq	%rbx, %rax
	jae	.Lacc_scalar
	vmovupd	(%rcx,%rax,8), %ymm3
	vmovupd	(%r10,%rax,8), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm4	/* s * B[k][j..j+3] */
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lacc_vec

	.p2align 4
.Lacc_scalar:
	cmpq	%rsi, %rax		/* j < nj ? */
	jae	.Lacc_done
	vmovsd	(%rcx,%rax,8), %xmm3
	vmovsd	(%r10,%rax,8), %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	%xmm3, (%rcx,%rax,8)
	addq	$1, %rax
	jmp	.Lacc_scalar
.Lacc_done:

	addq	$1, %r11
	leaq	(%r10,%rsi,8), %r10	/* next row of B */
	jmp	.Lk
.Lk_done:

	/* next row of C and A */
	leaq	(%rcx,%rsi,8), %rcx
	leaq	(%r8,%rdx,8), %r8
	subq	$1, %rdi
	jmp	.Lrow

.Ldone:
	vzeroupper
	popq	%rbx
	ret

	.size	gemm, .-gemm

	.section	.note.GNU-stack,"",@progbits
