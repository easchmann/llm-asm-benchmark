/* gesummv: y = alpha*A*x + beta*B*x
 *
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B, double *tmp,
 *              const double *x, double *y)
 *
 * Arguments:
 *   n     -> %rdi
 *   alpha -> %xmm0
 *   beta  -> %xmm1
 *   A     -> %rsi
 *   B     -> %rdx
 *   tmp   -> %rcx   (unused scratch)
 *   x     -> %r8
 *   y     -> %r9
 *
 * AVX only (no FMA, no AVX-512).
 */

	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	pushq	%rbx

	testq	%rdi, %rdi
	jle	.Ldone

	movq	%rdi, %r10
	andq	$-8, %r10		/* n rounded down to multiple of 8 */
	movq	%rdi, %r11
	andq	$-4, %r11		/* n rounded down to multiple of 4 */

	xorq	%rax, %rax		/* i = 0 */

.Lrow:
	/* four accumulators: 2 for A-row dot, 2 for B-row dot */
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm8, %ymm8, %ymm8
	vxorpd	%ymm9, %ymm9, %ymm9

	xorq	%rbx, %rbx		/* j = 0 */

	cmpq	%r10, %rbx
	jge	.Lskip8

.Lj8:
	vmovupd	(%r8,%rbx,8), %ymm4		/* x[j..j+3]   */
	vmovupd	32(%r8,%rbx,8), %ymm5		/* x[j+4..j+7] */

	vmulpd	(%rsi,%rbx,8), %ymm4, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2
	vmulpd	32(%rsi,%rbx,8), %ymm5, %ymm7
	vaddpd	%ymm7, %ymm8, %ymm8

	vmulpd	(%rdx,%rbx,8), %ymm4, %ymm6
	vaddpd	%ymm6, %ymm3, %ymm3
	vmulpd	32(%rdx,%rbx,8), %ymm5, %ymm7
	vaddpd	%ymm7, %ymm9, %ymm9

	addq	$8, %rbx
	cmpq	%r10, %rbx
	jl	.Lj8

.Lskip8:
	vaddpd	%ymm8, %ymm2, %ymm2
	vaddpd	%ymm9, %ymm3, %ymm3

	/* at most one more 4-wide block */
	cmpq	%r11, %rbx
	jge	.Lskip4

	vmovupd	(%r8,%rbx,8), %ymm4
	vmulpd	(%rsi,%rbx,8), %ymm4, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2
	vmulpd	(%rdx,%rbx,8), %ymm4, %ymm6
	vaddpd	%ymm6, %ymm3, %ymm3
	addq	$4, %rbx

.Lskip4:
	/* horizontal reduction of both accumulators */
	vextractf128 $1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2

	vextractf128 $1, %ymm3, %xmm5
	vaddpd	%xmm5, %xmm3, %xmm3
	vhaddpd	%xmm3, %xmm3, %xmm3

	/* scalar remainder (0..3 elements) */
.Ljt:
	cmpq	%rdi, %rbx
	jge	.Lstore
	vmovsd	(%r8,%rbx,8), %xmm4
	vmulsd	(%rsi,%rbx,8), %xmm4, %xmm6
	vaddsd	%xmm6, %xmm2, %xmm2
	vmulsd	(%rdx,%rbx,8), %xmm4, %xmm6
	vaddsd	%xmm6, %xmm3, %xmm3
	incq	%rbx
	jmp	.Ljt

.Lstore:
	vmulsd	%xmm0, %xmm2, %xmm2		/* alpha * (A*x)[i] */
	vmulsd	%xmm1, %xmm3, %xmm3		/* beta  * (B*x)[i] */
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9,%rax,8)

	/* advance to next row of A and B */
	leaq	(%rsi,%rdi,8), %rsi
	leaq	(%rdx,%rdi,8), %rdx

	incq	%rax
	cmpq	%rdi, %rax
	jl	.Lrow

.Ldone:
	vzeroupper
	popq	%rbx
	ret

	.size	gesummv, .-gesummv
	.section	.note.GNU-stack,"",@progbits
