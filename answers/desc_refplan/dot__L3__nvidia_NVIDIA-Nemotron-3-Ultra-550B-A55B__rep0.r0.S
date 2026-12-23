/* dot.S - AVX2 implementation of double dot(long n, const double *x, const double *y) */
/* System V AMD64 ABI: n in rdi, x in rsi, y in rdx, return in xmm0 */

	.section .text
	.globl dot
	.type dot, @function
	.align 16
dot:
	/* Clear vector accumulator (4 doubles) */
	vxorpd	%ymm0, %ymm0, %ymm0

	/* rax = n & -4 (largest multiple of 4 <= n) */
	mov	%rdi, %rax
	and	$-4, %rax

	/* rcx = element index i */
	xor	%rcx, %rcx

	/* Vector loop: process 4 doubles per iteration */
	.align 4
.Lvector:
	cmp	%rax, %rcx
	jge	.Lreduce

	vmovupd	(%rsi,%rcx,8), %ymm1        /* load x[i..i+3] */
	vmulpd	(%rdx,%rcx,8), %ymm1, %ymm1   /* multiply by y[i..i+3] */
	vaddpd	%ymm1, %ymm0, %ymm0           /* accumulate */

	add	$4, %rcx
	jmp	.Lvector

/* Reduce ymm0 (4 partial sums) to a scalar in xmm0 */
.Lreduce:
	vextractf128	$1, %ymm0, %xmm1      /* high 128 bits -> xmm1 */
	vaddpd		%xmm1, %xmm0, %xmm0   /* add high to low */
	vhaddpd		%xmm0, %xmm0, %xmm0   /* horizontal add: low lane = total sum */

	/* Scalar loop: handle remaining n % 4 elements */
	.align 4
.Lscalar:
	cmp	%rdi, %rcx
	jge	.Ldone

	movsd	(%rsi,%rcx,8), %xmm1
	mulsd	(%rdx,%rcx,8), %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	inc	%rcx
	jmp	.Lscalar

.Ldone:
	vzeroupper
	ret
	.size dot, .-dot
