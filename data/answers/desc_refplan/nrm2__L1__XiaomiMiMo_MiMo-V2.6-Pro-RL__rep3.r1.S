/* nrm2(n, x) -> sqrt( sum_{i=0}^{n-1} x[i]*x[i] )
 *
 * System V AMD64: n in %rdi, x in %rsi (const double *), result in %xmm0.
 * AVX (256 bit) vector loop over blocks of 4 doubles, scalar tail.
 * Only caller-saved registers are used; nothing is saved/restored.
 */

	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	/* rax = n & ~3 : number of elements covered by the vector loop */
	movq	%rdi, %rax
	andq	$-4, %rax

	xorq	%rcx, %rcx		/* i = 0 */
	vxorpd	%ymm0, %ymm0, %ymm0	/* vector accumulator = 0 */

	/* ---- vector loop: 4 doubles per iteration ---- */
.Lvec:
	cmpq	%rax, %rcx
	jae	.Lreduce
	vmovupd	(%rsi,%rcx,8), %ymm1	/* unaligned load of x[i..i+3] */
	vmulpd	%ymm1, %ymm1, %ymm1	/* squares */
	vaddpd	%ymm1, %ymm0, %ymm0	/* accumulator += squares  <-- fixed */
	addq	$4, %rcx
	jmp	.Lvec

	/* ---- horizontal reduction of ymm0 into the low lane of xmm0 ---- */
.Lreduce:
	vextractf128	$1, %ymm0, %xmm1	/* upper 128 bits */
	vaddpd	%xmm1, %xmm0, %xmm0		/* [a0+a2 , a1+a3] */
	vpermilpd	$1, %xmm0, %xmm1	/* swap the two lanes */
	vaddsd	%xmm1, %xmm0, %xmm0		/* low lane = sum so far */

	/* ---- scalar loop: tail elements (also all elements when n < 4) ---- */
.Lscalar:
	cmpq	%rdi, %rcx
	jae	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rcx
	jmp	.Lscalar

	/* ---- return sqrt(sum) ---- */
.Ldone:
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vzeroupper
	ret

	.size	nrm2, .-nrm2

	.section	.note.GNU-stack,"",@progbits
