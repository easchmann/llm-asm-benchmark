/* gesummv: y = alpha*A*x + beta*B*x
 *
 * void gesummv(long n, double alpha, double beta, const double *A,
 *              const double *B, double *tmp, const double *x, double *y)
 *
 * System V AMD64 args: n=%rdi, alpha=%xmm0, beta=%xmm1, A=%rsi, B=%rdx,
 *                      tmp=%rcx, x=%r8, y=%r9
 *
 * Strategy (single pass, tmp not needed):
 *   for each row i:
 *     dotA = sum_j A[i][j]*x[j]
 *     dotB = sum_j B[i][j]*x[j]
 *     y[i] = alpha*dotA + beta*dotB
 *
 * Rows are processed with AVX, 4 doubles per iteration using two vector
 * accumulators (one for A, one for B).  Leftover elements (n % 4) are done
 * scalar.  IMPORTANT: VEX-128 scalar instructions (vaddsd/vmulsd) zero the
 * upper 128 bits of their destination YMM register, so the scalar tail
 * accumulates into *separate* XMM registers and is merged into the total
 * only after the horizontal reduction of the vector accumulator; otherwise
 * the partial sums in lanes 2/3 would be destroyed.
 */

	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	pushq	%rbx
	pushq	%r12
	pushq	%r13

	/* Save arguments in registers we can rely on. */
	movq	%rdi, %rbx		/* rbx = n */
	movq	%rsi, %r12		/* r12 = current row of A */
	movq	%rdx, %r13		/* r13 = current row of B */

	vmovapd	%xmm0, %xmm10		/* xmm10 = alpha */
	vmovapd	%xmm1, %xmm11		/* xmm11 = beta  */

	xorl	%eax, %eax		/* rax = i */
.Lrow:
	/* per-row accumulators */
	vxorpd	%ymm0, %ymm0, %ymm0	/* vector acc, A side (lanes 0..3) */
	vxorpd	%ymm1, %ymm1, %ymm1	/* vector acc, B side (lanes 0..3) */
	vxorpd	%xmm2, %xmm2, %xmm2	/* scalar acc, A tail (separate!)  */
	vxorpd	%xmm3, %xmm3, %xmm3	/* scalar acc, B tail (separate!)  */

	/* vector portion: j in [0, n & ~3) */
	xorl	%r10d, %r10d		/* r10 = j */
	movq	%rbx, %r11
	andq	$-4, %r11		/* r11 = n & ~3 */
.Lvec:
	cmpq	%r11, %r10
	jae	.Ltail
	vmovupd	(%r12,%r10,8), %ymm4	/* A[i][j..j+3] */
	vmovupd	(%r13,%r10,8), %ymm5	/* B[i][j..j+3] */
	vmovupd	(%r8, %r10,8), %ymm6	/* x[j..j+3]    */
	vmulpd	%ymm4, %ymm6, %ymm4	/* A * x        */
	vmulpd	%ymm5, %ymm6, %ymm5	/* B * x        */
	vaddpd	%ymm4, %ymm0, %ymm0	/* accA += A*x  */
	vaddpd	%ymm5, %ymm1, %ymm1	/* accB += B*x  */
	addq	$4, %r10
	jmp	.Lvec

	/* scalar tail: j in [n & ~3, n) */
.Ltail:
	cmpq	%rbx, %r10
	jae	.Lstore
	vmovsd	(%r12,%r10,8), %xmm4	/* A[i][j] */
	vmulsd	(%r8, %r10,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2	/* scalar += A[i][j]*x[j] */
	vmovsd	(%r13,%r10,8), %xmm4	/* B[i][j] */
	vmulsd	(%r8, %r10,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3	/* scalar += B[i][j]*x[j] */
	incq	%r10
	jmp	.Ltail

.Lstore:
	/* horizontal reduce vector accA (ymm0), then add scalar tail (xmm2) */
	vextractf128	$1, %ymm0, %xmm4
	vaddpd	%xmm4, %xmm0, %xmm0	/* lanes: [p0+p2, p1+p3] */
	vhaddpd	%xmm0, %xmm0, %xmm0	/* lane0 = dotA (vector part) */
	vaddsd	%xmm2, %xmm0, %xmm0	/* lane0 = dotA total (ymm upper
					   bits are zeroed here, but all
					   partials are already merged) */
	vmulsd	%xmm10, %xmm0, %xmm0	/* alpha * dotA */

	/* horizontal reduce vector accB (ymm1), then add scalar tail (xmm3) */
	vextractf128	$1, %ymm1, %xmm4
	vaddpd	%xmm4, %xmm1, %xmm1
	vhaddpd	%xmm1, %xmm1, %xmm1	/* lane0 = dotB (vector part) */
	vaddsd	%xmm3, %xmm1, %xmm1	/* lane0 = dotB total */
	vmulsd	%xmm11, %xmm1, %xmm1	/* beta * dotB */

	vaddsd	%xmm1, %xmm0, %xmm0	/* alpha*dotA + beta*dotB */
	vmovsd	%xmm0, (%r9)		/* y[i] */

	leaq	(%r12,%rbx,8), %r12	/* next row of A */
	leaq	(%r13,%rbx,8), %r13	/* next row of B */
	incq	%rax
	cmpq	%rbx, %rax
	jb	.Lrow

	vzeroupper
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	gesummv, .-gesummv
