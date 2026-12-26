	.text
	.globl	gemm
	.type	gemm, @function

/* void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
 * rcx = C, r8 = A, r9 = B
 *
 * Computes C = beta * C + alpha * A * B, all row-major.
 */

gemm:
	pushq	%rbx

	movq	%rsi, %rbx
	andq	$-4, %rbx		/* rbx = nj rounded down to a multiple of 4 */

	vbroadcastsd %xmm1, %ymm5	/* ymm5 = beta in all four lanes */

.Lrow_loop:
	/* ---- scale current row of C by beta ---- */
	xorq	%rax, %rax		/* j = 0 */
.Lscale_vec:
	cmpq	%rbx, %rax
	jae	.Lscale_vec_done
	vmovupd	(%rcx,%rax,8), %ymm3
	vmulpd	%ymm5, %ymm3, %ymm3
	vmovupd	%ymm3, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lscale_vec
.Lscale_vec_done:
.Lscale_scalar:
	cmpq	%rsi, %rax
	jae	.Lscale_done
	vmovsd	(%rcx,%rax,8), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vmovsd	%xmm3, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lscale_scalar
.Lscale_done:

	/* ---- accumulate alpha * A[i][k] * B[k][:] into the C row ---- */
	xorq	%r11, %r11		/* k = 0 */
	movq	%r9, %r10		/* r10 -> row k of B */
.Lk_loop:
	cmpq	%rdx, %r11
	jae	.Lk_done

	vmovsd	(%r8,%r11,8), %xmm2	/* A[i][k] */
	vmulsd	%xmm0, %xmm2, %xmm2	/* s = alpha * A[i][k] */
	vbroadcastsd %xmm2, %ymm2	/* ymm2 = s in all four lanes */

	xorq	%rax, %rax		/* j = 0 */
.Lmac_vec:
	cmpq	%rbx, %rax
	jae	.Lmac_vec_done
	vmovupd	(%r10,%rax,8), %ymm4	/* B[k][j..j+3] */
	vmulpd	%ymm2, %ymm4, %ymm4	/* s * B[k][j..j+3] */
	vmovupd	(%rcx,%rax,8), %ymm3
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lmac_vec
.Lmac_vec_done:
.Lmac_scalar:
	cmpq	%rsi, %rax
	jae	.Lmac_done
	vmovsd	(%r10,%rax,8), %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4	/* s * B[k][j] */
	vmovsd	(%rcx,%rax,8), %xmm3
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	%xmm3, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lmac_scalar
.Lmac_done:

	incq	%r11
	leaq	(%r10,%rsi,8), %r10	/* advance one row of B */
	jmp	.Lk_loop
.Lk_done:

	/* advance to the next row of C and A */
	leaq	(%rcx,%rsi,8), %rcx
	leaq	(%r8,%rdx,8), %r8
	decq	%rdi
	jnz	.Lrow_loop

	vzeroupper
	popq	%rbx
	ret
	.size	gemm, .-gemm

	.section	.note.GNU-stack,"",@progbits
