/* void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * C = alpha * A * B + beta * C, all row-major.
 *
 * System V: ni=rdi, nj=rsi, nk=rdx, C=rcx, A=r8, B=r9,
 *           alpha=xmm0, beta=xmm1.
 */
	.text
	.globl	gemm
	.type	gemm, @function
gemm:
	pushq	%rbx
	movq	%rsi, %rbx
	andq	$-4, %rbx		/* rbx = nj & -4: end of vector part */

	vbroadcastsd %xmm1, %ymm5	/* ymm5 = {beta,beta,beta,beta} */

.Lrow_loop:
	testq	%rdi, %rdi
	jle	.Ldone			/* no more rows of C */

	/* C[i][:] *= beta */
	xorq	%rax, %rax		/* j = 0 */
.Lscale_vec:
	cmpq	%rbx, %rax		/* while j < nj&-4 */
	jge	.Lscale_scalar
	vmovupd	(%rcx,%rax,8), %ymm3
	vmulpd	%ymm5, %ymm3, %ymm3
	vmovupd	%ymm3, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lscale_vec
.Lscale_scalar:
	cmpq	%rsi, %rax		/* while j < nj */
	jge	.Lk_init
	vmovsd	(%rcx,%rax,8), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vmovsd	%xmm3, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lscale_scalar

	/* C[i][:] += alpha * A[i][k] * B[k][:] for k = 0..nk-1 */
.Lk_init:
	xorq	%r11, %r11		/* k = 0 */
	movq	%r9, %r10		/* r10 = &B[k][0] */
.Lk_loop:
	cmpq	%rdx, %r11		/* while k < nk */
	jge	.Lrow_next
	vmovsd	(%r8,%r11,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2	/* xmm2 = s = alpha * A[i][k] */
	vbroadcastsd %xmm2, %ymm2	/* ymm2 = {s,s,s,s} */
	xorq	%rax, %rax		/* j = 0 */
.Lk_vec:
	cmpq	%rbx, %rax		/* while j < nj&-4 */
	jge	.Lk_scalar
	vmovupd	(%r10,%rax,8), %ymm3	/* B[k][j..j+3] */
	vmulpd	%ymm2, %ymm3, %ymm3
	vmovupd	(%rcx,%rax,8), %ymm4	/* C[i][j..j+3] */
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lk_vec
.Lk_scalar:
	cmpq	%rsi, %rax		/* while j < nj */
	jge	.Lk_next
	vmovsd	(%r10,%rax,8), %xmm3	/* B[k][j] */
	vmulsd	%xmm2, %xmm3, %xmm3	/* xmm2 = s */
	vmovsd	(%rcx,%rax,8), %xmm4	/* C[i][j] */
	vaddsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lk_scalar
.Lk_next:
	incq	%r11
	leaq	(%r10,%rsi,8), %r10	/* next row of B */
	jmp	.Lk_loop

.Lrow_next:
	leaq	(%rcx,%rsi,8), %rcx	/* next row of C */
	leaq	(%r8,%rdx,8), %r8	/* next row of A */
	decq	%rdi
	jmp	.Lrow_loop

.Ldone:
	popq	%rbx
	vzeroupper
	ret
	.size	gemm, .-gemm

	.section	.note.GNU-stack,"",@progbits
