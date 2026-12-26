/* gesummv.S
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 * SysV ABI:  rdi = n
 *            xmm0 = alpha, xmm1 = beta
 *            rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
 *
 * A and B are n x n, row-major.  For each row i:
 *     tmp[i] = sum_j A[i][j] * x[j]
 *     y[i]   = alpha * tmp[i] + beta * sum_j B[i][j] * x[j]
 */

	.file		"gesummv.S"
	.text
	.globl		gesummv
	.type		gesummv, @function
gesummv:
	vzeroupper

	movq	%rdi, %rax		/* rax = n & -4  (vector chunk limit) */
	andq	$-4, %rax

	xorl	%r10d, %r10d		/* i = 0 */

.Lrow:
	cmpq	%rdi, %r10
	jge	.Ldone			/* i >= n -> finished */

	vxorpd	%ymm2, %ymm2, %ymm2	/* sum_A = 0 */
	vxorpd	%ymm3, %ymm3, %ymm3	/* sum_B = 0 */
	xorl	%r11d, %r11d		/* j = 0 */
	cmpq	%rax, %r11
	jge	.Lreduce		/* n < 4: no vector work */

	/* ---- vector part: columns j .. j+3 ---- */
	.p2align 4,,15
.Lvec:
	vmovupd	(%r8,%r11,8), %ymm4		/* x[j..j+3] */
	vmulpd	(%rsi,%r11,8), %ymm4, %ymm5	/* A row * x */
	vaddpd	%ymm5, %ymm2, %ymm2
	vmulpd	(%rdx,%r11,8), %ymm4, %ymm5	/* B row * x */
	vaddpd	%ymm5, %ymm3, %ymm3
	addq	$4, %r11
	cmpq	%rax, %r11
	jl	.Lvec

	/* ---- horizontal reductions to scalars ---- */
.Lreduce:
	vextractf128	$1, %ymm2, %xmm4
	vaddpd		%xmm4, %xmm2, %xmm2
	vpermilpd	$1, %xmm2, %xmm4
	vaddpd		%xmm4, %xmm2, %xmm2	/* xmm2[0] = sum_A */

	vextractf128	$1, %ymm3, %xmm5
	vaddpd		%xmm5, %xmm3, %xmm3
	vpermilpd	$1, %xmm3, %xmm5
	vaddpd		%xmm5, %xmm3, %xmm3	/* xmm3[0] = sum_B */

	/* ---- scalar tail: columns j .. n-1 ---- */
	cmpq	%rdi, %r11
	jge	.Lstore

	.p2align 4,,15
.Lsca:
	vmovsd	(%r8,%r11,8), %xmm4		/* x[j] */
	vmovsd	(%rsi,%r11,8), %xmm6
	vmulsd	%xmm4, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm2, %xmm2
	vmovsd	(%rdx,%r11,8), %xmm6
	vmulsd	%xmm4, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm3, %xmm3
	addq	$1, %r11
	cmpq	%rdi, %r11
	jl	.Lsca

	/* ---- store results for row i ---- */
.Lstore:
	vmovsd	%xmm2, (%rcx,%r10,8)		/* tmp[i] = sum_A */
	vmulsd	%xmm0, %xmm2, %xmm2		/* alpha * sum_A */
	vmulsd	%xmm1, %xmm3, %xmm3		/* beta  * sum_B */
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9,%r10,8)		/* y[i] = alpha*sum_A + beta*sum_B */

	/* advance row pointers by 8*n bytes */
	leaq	(%rsi,%rdi,8), %rsi
	leaq	(%rdx,%rdi,8), %rdx
	incq	%r10
	jmp	.Lrow

.Ldone:
	vzeroupper
	ret

	.size		gesummv, .-gesummv
	.section	.note.GNU-stack,"",@progbits
