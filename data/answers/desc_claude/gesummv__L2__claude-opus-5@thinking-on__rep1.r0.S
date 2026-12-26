/* gesummv: y = alpha*A*x + beta*B*x
 *
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B, double *tmp,
 *              const double *x, double *y)
 *
 * System V AMD64:
 *   rdi = n
 *   xmm0 = alpha
 *   xmm1 = beta
 *   rsi = A
 *   rdx = B
 *   rcx = tmp   (scratch, unused here)
 *   r8  = x
 *   r9  = y
 *
 * Uses AVX only (no FMA, no AVX-512).
 */

	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	testq	%rdi, %rdi
	jle	.Ldone

	movq	%rdi, %r11
	shlq	$3, %r11		/* row stride in bytes = n*8 */
	xorq	%r10, %r10		/* i = 0 */

	.p2align 4
.Lrow:
	/* four accumulators: A -> ymm2, ymm3 ; B -> ymm4, ymm5 */
	vxorpd	%xmm2, %xmm2, %xmm2
	vxorpd	%xmm3, %xmm3, %xmm3
	vxorpd	%xmm4, %xmm4, %xmm4
	vxorpd	%xmm5, %xmm5, %xmm5

	xorq	%rax, %rax		/* j = 0 */

	/* ---- main loop: 8 elements per iteration ---- */
	movq	%rdi, %rcx
	andq	$-8, %rcx
	cmpq	%rcx, %rax
	jae	.Ltail4

	.p2align 4
.Lvec8:
	vmovupd	(%r8,%rax,8), %ymm8
	vmovupd	32(%r8,%rax,8), %ymm9

	vmovupd	(%rsi,%rax,8), %ymm10
	vmovupd	32(%rsi,%rax,8), %ymm11
	vmulpd	%ymm8, %ymm10, %ymm10
	vmulpd	%ymm9, %ymm11, %ymm11
	vaddpd	%ymm10, %ymm2, %ymm2
	vaddpd	%ymm11, %ymm3, %ymm3

	vmovupd	(%rdx,%rax,8), %ymm10
	vmovupd	32(%rdx,%rax,8), %ymm11
	vmulpd	%ymm8, %ymm10, %ymm10
	vmulpd	%ymm9, %ymm11, %ymm11
	vaddpd	%ymm10, %ymm4, %ymm4
	vaddpd	%ymm11, %ymm5, %ymm5

	addq	$8, %rax
	cmpq	%rcx, %rax
	jb	.Lvec8

.Ltail4:
	/* ---- 4-element block ---- */
	movq	%rdi, %rcx
	andq	$-4, %rcx
	cmpq	%rcx, %rax
	jae	.Lreduce

	.p2align 4
.Lvec4:
	vmovupd	(%r8,%rax,8), %ymm8
	vmovupd	(%rsi,%rax,8), %ymm10
	vmovupd	(%rdx,%rax,8), %ymm11
	vmulpd	%ymm8, %ymm10, %ymm10
	vmulpd	%ymm8, %ymm11, %ymm11
	vaddpd	%ymm10, %ymm2, %ymm2
	vaddpd	%ymm11, %ymm4, %ymm4
	addq	$4, %rax
	cmpq	%rcx, %rax
	jb	.Lvec4

.Lreduce:
	/* horizontal reduction of the two accumulator pairs */
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm5, %ymm4, %ymm4

	vextractf128 $1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2	/* sumA in xmm2[0] */

	vextractf128 $1, %ymm4, %xmm5
	vaddpd	%xmm5, %xmm4, %xmm4
	vhaddpd	%xmm4, %xmm4, %xmm4	/* sumB in xmm4[0] */

	/* ---- scalar remainder ---- */
	cmpq	%rdi, %rax
	jae	.Lstore

	.p2align 4
.Lscalar:
	vmovsd	(%r8,%rax,8), %xmm8
	vmovsd	(%rsi,%rax,8), %xmm9
	vmulsd	%xmm8, %xmm9, %xmm9
	vaddsd	%xmm9, %xmm2, %xmm2
	vmovsd	(%rdx,%rax,8), %xmm9
	vmulsd	%xmm8, %xmm9, %xmm9
	vaddsd	%xmm9, %xmm4, %xmm4
	addq	$1, %rax
	cmpq	%rdi, %rax
	jb	.Lscalar

.Lstore:
	vmulsd	%xmm0, %xmm2, %xmm2	/* alpha * (A x)_i */
	vmulsd	%xmm1, %xmm4, %xmm4	/* beta  * (B x)_i */
	vaddsd	%xmm4, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9,%r10,8)

	addq	%r11, %rsi		/* next row of A */
	addq	%r11, %rdx		/* next row of B */
	addq	$1, %r10
	cmpq	%rdi, %r10
	jb	.Lrow

.Ldone:
	vzeroupper
	ret
	.size	gesummv, .-gesummv
	.section	.note.GNU-stack,"",@progbits
