/* dot product: dot(long n, const double *x, const double *y) */
/* System V AMD64 calling convention, AT&T syntax */
/* Uses AVX/AVX2 (256-bit vectors) for main loop, scalar tail */

	.text
	.globl	dot
	.type	dot, @function
dot:
	/* rdi = n, rsi = x, rdx = y */
	xorl	%eax, %eax		/* i = 0 */
	vxorpd	%ymm0, %ymm0, %ymm0	/* vector accumulator = 0 */

	/* main vector loop while n >= 4 */
	cmpq	$4, %rdi
	jl	.Lremaining
.Lloop_vec:
	vmovupd	(%rsi,%rax,8), %ymm1	/* load 4 doubles from x[i] */
	vmovupd	(%rdx,%rax,8), %ymm2	/* load 4 doubles from y[i] */
	vmulpd	%ymm2, %ymm1, %ymm1	/* multiply */
	vaddpd	%ymm1, %ymm0, %ymm0	/* accumulate */
	addq	$4, %rax		/* i += 4 */
	subq	$4, %rdi		/* n -= 4 */
	cmpq	$4, %rdi
	jge	.Lloop_vec

	/* reduce the 4‑lane accumulator to a scalar in xmm0 */
	vextractf128	$1, %ymm0, %xmm1	/* ymm0 high half -> xmm1 */
	vaddpd	%xmm1, %xmm0, %xmm0	/* xmm0 = low + high (two sums) */
	vhaddpd	%xmm0, %xmm0, %xmm0	/* horizontal add -> total */

.Lremaining:
	/* scalar tail for n < 4 */
	testq	%rdi, %rdi
	jle	.Ldone
.Lloop_scalar:
	vmovsd	(%rsi,%rax,8), %xmm1	/* load one double */
	vmulsd	(%rdx,%rax,8), %xmm1, %xmm1	/* multiply */
	vaddsd	%xmm1, %xmm0, %xmm0	/* accumulate */
	incq	%rax
	decq	%rdi
	jnz	.Lloop_scalar

.Ldone:
	vzeroupper			/* clean up upper YMM state */
	ret
	.size	dot, .-dot

	.section	.note.GNU-stack,"",@progbits
