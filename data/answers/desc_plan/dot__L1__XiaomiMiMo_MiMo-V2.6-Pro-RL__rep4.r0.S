/* dot(long n, const double *x, const double *y)  --  x86-64 SysV, AT&T/GAS */

	.text
	.globl	dot
	.type	dot, @function
dot:
	.cfi_startproc

	/* accumulators: %ymm0 = blocks 0..3 sums, %ymm1 = blocks 4..7 sums */
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1

	/* element index i, counted in elements (sib scale 8 == sizeof(double)) */
	xorq	%r8, %r8

	/* main vector loop: 8 elements (2 x 256-bit) per iteration */
	movq	%rdi, %rcx
	shrq	$3, %rcx			/* %rcx = n >> 3 */
	testq	%rcx, %rcx
	je	.Lafter8

.Lloop8:
	vmovupd	(%rsi,%r8,8), %ymm2		/* x[i .. i+3]   */
	vmovupd	32(%rsi,%r8,8), %ymm3		/* x[i+4 .. i+7] */
	vmovupd	(%rdx,%r8,8), %ymm4		/* y[i .. i+3]   */
	vmovupd	32(%rdx,%r8,8), %ymm5		/* y[i+4 .. i+7] */
	vmulpd	%ymm4, %ymm2, %ymm2
	vmulpd	%ymm5, %ymm3, %ymm3
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm1, %ymm1
	addq	$8, %r8
	decq	%rcx
	jne	.Lloop8

.Lafter8:
	/* scalar tail accumulator (kept separate from %ymm0/%ymm1) */
	vxorpd	%xmm6, %xmm6, %xmm6

	/* remainder count */
	movq	%rdi, %rcx
	andq	$7, %rcx			/* %rcx = n & 7, range 0..7 */

	/* optional single 4-wide block when remainder >= 4 */
	cmpq	$4, %rcx
	jb	.Lscalar
	vmovupd	(%rsi,%r8,8), %ymm2		/* x[i .. i+3] */
	vmovupd	(%rdx,%r8,8), %ymm3		/* y[i .. i+3] */
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$4, %r8
	subq	$4, %rcx

	/* scalar tail: 0..3 remaining elements */
.Lscalar:
	testq	%rcx, %rcx
	je	.Lreduce
.Lloop1:
	vmovsd	(%rsi,%r8,8), %xmm2		/* x[i] */
	vmovsd	(%rdx,%r8,8), %xmm3		/* y[i] */
	vmulsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm6, %xmm6
	addq	$1, %r8
	decq	%rcx
	jne	.Lloop1

	/* horizontal reduction */
.Lreduce:
	vaddpd	%ymm1, %ymm0, %ymm0		/* 4 partial sums */
	vextractf128 $1, %ymm0, %xmm2		/* upper 4 -> xmm2 halves... */
	vaddpd	%xmm2, %xmm0, %xmm0		/* 2 values low/high lane */
	vpermilpd $1, %xmm0, %xmm1		/* high double -> low lane */
	vaddsd	%xmm1, %xmm0, %xmm0		/* full vector sum */
	vaddsd	%xmm6, %xmm0, %xmm0		/* fold in scalar tail */
	vzeroupper
	ret

	.size	dot, .-dot
	.cfi_endproc

	.section	.note.GNU-stack,"",@progbits
