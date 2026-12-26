/* nrm2(n, x) -> sqrt(sum(x[i]^2))
 * System V x86-64: n in %rdi, x in %rsi, result in %xmm0.
 * Vector phase (AVX, 4 doubles at a time) + scalar tail. */

	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	/* rax = n & ~3 : number of elements handled by the vector loop */
	movq	%rdi, %rax
	andq	$-4, %rax

	xorq	%rcx, %rcx		/* i = 0 */
	vxorpd	%ymm0, %ymm0, %ymm0	/* accumulator = 0 */

	/* ---- vector loop: 4 doubles per iteration ---- */
.Lvec:
	cmpq	%rax, %rcx
	jae	.Lreduce
	vmovupd	(%rsi,%rcx,8), %ymm1	/* unaligned load of x[i..i+3] */
	vmulpd	%ymm1, %ymm1, %ymm1	/* squares */
	vaddpd	%ymm0, %ymm0, %ymm1	/* accumulate */
	addq	$4, %rcx
	jmp	.Lvec

	/* ---- horizontal reduction of ymm0 into the low lane of xmm0 ---- */
.Lreduce:
	vextractf128	$1, %ymm0, %xmm1	/* upper 128 bits */
	vaddpd	%xmm1, %xmm0, %xmm0		/* [a0+a2 , a1+a3] */
	vpermilpd	$1, %xmm0, %xmm1	/* swap the two lanes */
	vaddsd	%xmm1, %xmm0, %xmm0		/* low lane = total sum so far */

	/* ---- scalar loop: remaining tail (also handles n < 4) ---- */
.Lscalar:
	cmpq	%rdi, %rcx
	jae	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rcx
	jmp	.Lscalar

	/* ---- square root of the sum ---- */
.Ldone:
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vzeroupper
	ret

	.size	nrm2, .-nrm2

	.section	.note.GNU-stack,"",@progbits
