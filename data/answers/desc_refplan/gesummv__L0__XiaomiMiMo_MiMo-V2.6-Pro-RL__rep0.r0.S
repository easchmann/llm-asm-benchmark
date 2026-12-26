/*  void gesummv(long n, double alpha, double beta,
 *               const double *A, const double *B, double *tmp,
 *               const double *x, double *y)
 *
 *  System V ABI: n=%rdi, alpha=%xmm0, beta=%xmm1, A=%rsi, B=%rdx,
 *                tmp=%rcx, x=%r8, y=%r9.
 */

	.text
	.globl	gesummv
	.type	gesummv, @function
	.p2align 4
gesummv:
	movq	%rdi, %rax
	andq	$-4, %rax		/* rax = n & -4 : vector limit  */
	xorl	%r10d, %r10d		/* i = 0 */

	.p2align 4
.Lrow:
	vxorpd	%ymm2, %ymm2, %ymm2	/* accumulator for the A-row (tmp) */
	vxorpd	%ymm3, %ymm3, %ymm3	/* accumulator for the B-row (y)   */
	xorl	%r11d, %r11d		/* j = 0 */

	cmpq	%rax, %r11
	jge	.Lreduce

	.p2align 4
.Lvec:					/* j = 0,4,8,...  (4 columns) */
	vmovupd	(%r8,%r11,8), %ymm4		/* x[j..j+3] */
	vmulpd	(%rsi,%r11,8), %ymm4, %ymm5	/* A row * x */
	vaddpd	%ymm5, %ymm2, %ymm2
	vmulpd	(%rdx,%r11,8), %ymm4, %ymm5	/* B row * x */
	vaddpd	%ymm5, %ymm3, %ymm3
	addq	$4, %r11
	cmpq	%rax, %r11
	jl	.Lvec

.Lreduce:
	/* fold the 4 lane partial sums of ymm2 -> scalar in xmm2 */
	vextractf128 $1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2		/* [v0+v2 , v1+v3] */
	vunpckhpd %xmm2, %xmm2, %xmm4		/* [v1+v3 , v1+v3] */
	vaddsd	%xmm4, %xmm2, %xmm2		/* total A sum */

	/* fold the 4 lane partial sums of ymm3 -> scalar in xmm3 */
	vextractf128 $1, %ymm3, %xmm5
	vaddpd	%xmm5, %xmm3, %xmm3
	vunpckhpd %xmm3, %xmm3, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3		/* total B sum */

	/* scalar tail: remaining columns j = (n&-4) .. n-1     */
	cmpq	%rdi, %r11
	jge	.Lscale

	.p2align 4
.Lsloop:
	vmovsd	(%r8,%r11,8), %xmm4		/* x[j] */
	vmulsd	(%rsi,%r11,8), %xmm4, %xmm5	/* A[i][j]*x[j] */
	vaddsd	%xmm5, %xmm2, %xmm2
	vmulsd	(%rdx,%r11,8), %xmm4, %xmm5	/* B[i][j]*x[j] */
	vaddsd	%xmm5, %xmm3, %xmm3
	addq	$1, %r11
	cmpq	%rdi, %r11
	jl	.Lsloop

.Lscale:
	vmovsd	%xmm2, (%rcx,%r10,8)		/* tmp[i] = A sum */
	vmulsd	%xmm2, %xmm0, %xmm4		/* alpha * tmp[i] */
	vmulsd	%xmm3, %xmm1, %xmm5		/* beta  * B sum  */
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r9,%r10,8)		/* y[i] */

	leaq	(%rsi,%rdi,8), %rsi		/* next row of A */
	leaq	(%rdx,%rdi,8), %rdx		/* next row of B */
	incq	%r10
	cmpq	%rdi, %r10
	jl	.Lrow

	vzeroupper
	ret
	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
