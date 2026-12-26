/*
 * nrm2.S -- Euclidean norm ||x||_2 = sqrt(sum_i x[i]^2)
 *
 * double nrm2(long n, const double *x);
 *   n   -> rdi
 *   x   -> rsi
 *   ret -> xmm0
 *
 * System V AMD64 ABI: only caller-saved registers are touched, no stack frame.
 * Uses SSE2/AVX (128/256-bit), no AVX-512, calls nothing.
 */

	.file	"nrm2.S"

	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	/* ymm0 = [sum0, sum1, sum2, sum3] accumulator of squares */
	vxorpd	%ymm0, %ymm0, %ymm0

	movq	%rdi, %rax
	andq	$-4, %rax		/* rax = n & ~3 : end of vector part */
	xorl	%ecx, %ecx		/* i = 0 */

	testq	%rax, %rax
	je	.Lreduce		/* n < 4: skip the vector loop */

	.p2align 4,,15
.Lvloop:
	vmovupd	(%rsi,%rcx,8), %ymm1	/* unaligned load of x[i..i+3] */
	vmulpd	%ymm1, %ymm1, %ymm1	/* x[i..i+3]^2 */
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jb	.Lvloop

.Lreduce:
	/* collapse the 4 accumulator lanes into the low lane of xmm0 */
	vextractf128	$1, %ymm0, %xmm1	/* xmm1 = [sum2, sum3] */
	vaddpd	%xmm1, %xmm0, %xmm0		/* xmm0 = [s0+s2, s1+s3] */
	vunpckhpd	%xmm0, %xmm0, %xmm1	/* xmm1[0] = s1+s3 */
	vaddsd	%xmm1, %xmm0, %xmm0		/* xmm0[0] = s0+s1+s2+s3 */

	/* scalar tail: i = n & ~3 .. n-1 */
	jmp	.Lscheck
	.p2align 4,,15
.Lsloop:
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$1, %rcx
.Lscheck:
	cmpq	%rdi, %rcx
	jb	.Lsloop

	vsqrtsd	%xmm0, %xmm0, %xmm0
	vzeroupper
	ret

	.size	nrm2, .-nrm2

	.section	.note.GNU-stack,"",@progbits
