	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	/* rdi = n, rsi = x */

	/* zero the four vector accumulators */
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	/* rax = i = 0 */
	xorl	%eax, %eax

	/* rcx = n & -16 (bound for the 16-wide loop) */
	movq	%rdi, %rcx
	andq	$-16, %rcx

	/* rdx = n & -4 (bound for the 4-wide loop) */
	movq	%rdi, %rdx
	andq	$-4, %rdx

	/* ---- main loop: 16 doubles per iteration ---- */
.Lloop16:
	cmpq	%rcx, %rax
	jnb	.Ldone16
	vmovupd	(%rsi,%rax,8), %ymm4
	vmovupd	32(%rsi,%rax,8), %ymm5
	vmovupd	64(%rsi,%rax,8), %ymm6
	vmovupd	96(%rsi,%rax,8), %ymm7
	vmulpd	%ymm4, %ymm4, %ymm4
	vmulpd	%ymm5, %ymm5, %ymm5
	vmulpd	%ymm6, %ymm6, %ymm6
	vmulpd	%ymm7, %ymm7, %ymm7
	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3
	addq	$16, %rax
	jmp	.Lloop16
.Ldone16:

	/* combine the four accumulators into ymm0 */
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	/* ---- 4-wide loop: handles remaining full vectors (0-3 iters) ---- */
.Lloop4:
	cmpq	%rdx, %rax
	jnb	.Ldone4
	vmovupd	(%rsi,%rax,8), %ymm4
	vmulpd	%ymm4, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$4, %rax
	jmp	.Lloop4
.Ldone4:

	/* ---- horizontal reduction: ymm0 -> scalar in xmm0 ---- */
	vextractf128	$1, %ymm0, %xmm1	/* xmm1 = high 128 bits */
	vaddpd	%xmm1, %xmm0, %xmm0		/* two partial sums left */
	vunpckhpd	%xmm0, %xmm0, %xmm1	/* xmm1 low = xmm0 lane 1 */
	vaddsd	%xmm1, %xmm0, %xmm0		/* total in xmm0 low */

	/* ---- scalar tail: handles last 0-3 elements ---- */
.Lloop1:
	cmpq	%rdi, %rax
	jnb	.Ldone1
	vmovsd	(%rsi,%rax,8), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$1, %rax
	jmp	.Lloop1
.Ldone1:

	/* return sqrt(sum) in xmm0 */
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vzeroupper
	ret
	.size	nrm2, .-nrm2

	.section	.note.GNU-stack,"",@progbits
