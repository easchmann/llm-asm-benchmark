/*  void gesummv(long n, double alpha, double beta,
 *               const double *A, const double *B,
 *               double *tmp, const double *x, double *y)
 *
 * System V ABI:
 *   rdi = n, xmm0 = alpha, xmm1 = beta
 *   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
 */

	.text
	.globl gesummv
	.type gesummv, @function
	.p2align 4
gesummv:
	xorl %r10d, %r10d			/* i = 0 */

	.p2align 4
.Lrow:
	vxorpd %ymm2, %ymm2, %ymm2		/* accumulator for row i of A */
	vxorpd %ymm3, %ymm3, %ymm3		/* accumulator for row i of B */
	xorl %r11d, %r11d			/* j = 0 */

	/* ---- vector part: while j + 4 <= n ---- */
	.p2align 4
.Lvec_test:
	leaq 4(%r11), %rax
	cmpq %rdi, %rax
	jg .Lreduce

	vmovupd (%r8,%r11,8), %ymm4		/* x[j..j+3] */
	vmulpd (%rsi,%r11,8), %ymm4, %ymm5
	vaddpd %ymm5, %ymm2, %ymm2
	vmulpd (%rdx,%r11,8), %ymm4, %ymm5
	vaddpd %ymm5, %ymm3, %ymm3

	addq $4, %r11
	jmp .Lvec_test

	/* ---- horizontal reduction of ymm2 / ymm3 ---- */
.Lreduce:
	vextractf128 $1, %ymm2, %xmm4
	vaddpd %xmm4, %xmm2, %xmm2		/* (l0+l2, l1+l3) */
	vpermilpd $1, %xmm2, %xmm4
	vaddsd %xmm4, %xmm2, %xmm2		/* total for A */

	vextractf128 $1, %ymm3, %xmm4
	vaddpd %xmm4, %xmm3, %xmm3
	vpermilpd $1, %xmm3, %xmm4
	vaddsd %xmm4, %xmm3, %xmm3		/* total for B */

	/* ---- scalar tail: while j < n ---- */
	.p2align 4
.Lscalar:
	cmpq %rdi, %r11
	jge .Lstore

	vmovsd (%rsi,%r11,8), %xmm4
	vmulsd (%r8,%r11,8), %xmm4, %xmm4
	vaddsd %xmm4, %xmm2, %xmm2

	vmovsd (%rdx,%r11,8), %xmm4
	vmulsd (%r8,%r11,8), %xmm4, %xmm4
	vaddsd %xmm4, %xmm3, %xmm3

	incq %r11
	jmp .Lscalar

	/* ---- store results and advance row pointers ---- */
.Lstore:
	vmovsd %xmm2, (%rcx,%r10,8)		/* tmp[i] = sum A[i][j]*x[j] */
	vmulsd %xmm0, %xmm2, %xmm2		/* alpha * tmp[i] */
	vmulsd %xmm1, %xmm3, %xmm4		/* beta  * sum B[i][j]*x[j] */
	vaddsd %xmm4, %xmm2, %xmm2
	vmovsd %xmm2, (%r9,%r10,8)		/* y[i] */

	leaq (,%rdi,8), %rax			/* row stride = 8*n bytes */
	addq %rax, %rsi
	addq %rax, %rdx

	incq %r10
	cmpq %rdi, %r10
	jl .Lrow

	vzeroupper
	ret

	.size gesummv, .-gesummv

	.section .note.GNU-stack,"",@progbits
