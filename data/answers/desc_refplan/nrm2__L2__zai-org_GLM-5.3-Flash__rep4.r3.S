	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	/* %rdi = n, %rsi = x; result -> %xmm0 */
	movq	%rdi, %rax
	andq	$-4, %rax		/* %rax = n & -4 (largest multiple of 4 <= n) */
	xorq	%rcx, %rcx		/* i = 0 */
	vxorpd	%ymm0, %ymm0, %ymm0	/* vector accumulator of squares = 0 */

	/* Vector loop: process 4 doubles per iteration.
	   AT&T VEX operand order: (src2, src1, dst) -> dst = src1 op src2 */
.Lvec:
	cmpq	%rax, %rcx
	jae	.Lreduce
	vmovupd	(%rsi,%rcx,8), %ymm1
	vmulpd	%ymm1, %ymm1, %ymm1	/* ymm1 = squares of the 4 elements */
	vaddpd	%ymm1, %ymm0, %ymm0	/* ymm0 = acc + squares */
	addq	$4, %rcx
	jmp	.Lvec

	/* Reduce the four accumulator lanes into the low lane of xmm0 */
.Lreduce:
	testq	%rax, %rax
	je	.Lscalar
	vextractf128	$1, %ymm0, %xmm1	/* xmm1 = lanes 2,3 */
	vaddpd	%xmm1, %xmm0, %xmm0	/* lane0 = x0+x2, lane1 = x1+x3 */
	vunpckhpd %xmm0, %xmm0, %xmm1	/* xmm1 = {high qword, high qword} */
	vaddsd	%xmm1, %xmm0, %xmm0	/* low lane = sum of all four squares */
	vzeroupper

	/* Scalar tail: i from rax to n-1 */
.Lscalar:
	movq	%rax, %rcx
	cmpq	%rdi, %rcx
	jae	.Ldone
.Lsloop:
	vmovsd	(%rsi,%rcx,8), %xmm1	/* xmm1 = x[i] */
	vmulsd	%xmm1, %xmm1, %xmm1	/* xmm1 = x[i]^2 */
	vaddsd	%xmm1, %xmm0, %xmm0	/* accumulate */
	incq	%rcx
	cmpq	%rdi, %rcx
	jb	.Lsloop

.Ldone:
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vzeroupper
	ret
	.size	nrm2, .-nrm2
