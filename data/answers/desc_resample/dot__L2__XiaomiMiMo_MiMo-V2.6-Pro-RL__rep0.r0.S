	.text
	.globl	dot
	.type	dot, @function

/* double dot(long n, const double *x, const double *y)
   System V ABI: n = %rdi, x = %rsi, y = %rdx, result in %xmm0.       */

dot:
	vxorpd	%ymm0, %ymm0, %ymm0		/* 4 partial sums, 4 doubles each	*/
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	movq	%rdi, %rcx
	andq	$3, %rdi			/* %rdi = n % 4  (tail count)		*/
	shrq	$2, %rcx			/* %rcx = n / 4  (blocks of 4)		*/
	jz	.Lreduce			/* nothing full-sized to do		*/

	.p2align 4
.Lloop:
	vmovupd	(%rsi), %ymm4			/* 16 elements, unrolled x4		*/
	vmulpd	(%rdx), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	vmovupd	32(%rsi), %ymm5
	vmulpd	32(%rdx), %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1

	vmovupd	64(%rsi), %ymm6
	vmulpd	64(%rdx), %ymm6, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2

	vmovupd	96(%rsi), %ymm7
	vmulpd	96(%rdx), %ymm7, %ymm7
	vaddpd	%ymm7, %ymm3, %ymm3

	addq	$128, %rsi
	addq	$128, %rdx
	decq	%rcx
	jnz	.Lloop

.Lreduce:
	vaddpd	%ymm1, %ymm0, %ymm0		/* fold the four accumulators		*/
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	vextractf128 $1, %ymm0, %xmm1		/* fold the two 128-bit halves		*/
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1		/* fold the two remaining doubles	*/
	vaddsd	%xmm1, %xmm0, %xmm0

	testq	%rdi, %rdi			/* tail elements left?			*/
	jz	.Ldone

	.p2align 4
.Ltail:
	vmovsd	(%rsi), %xmm4
	vmulsd	(%rdx), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jnz	.Ltail

.Ldone:
	vzeroupper
	ret

	.size	dot, .-dot

	.section .note.GNU-stack,"",@progbits
