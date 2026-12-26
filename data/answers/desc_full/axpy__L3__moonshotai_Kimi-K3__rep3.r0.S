/* void axpy(long n, double a, const double *x, double *y)
 *
 * System V AMD64 calling convention:
 *   rdi = n, xmm0 = a, rsi = x, rdx = y
 *
 * Computes y[i] += a * x[i] for i = 0 .. n-1, in place.
 * Uses AVX2 (256-bit) main loop, 8 elements per iteration,
 * then a 4-wide step, then a scalar tail.
 */
	.text
	.globl	axpy
	.type	axpy, @function
axpy:
	vbroadcastsd	%xmm0, %ymm1	/* ymm1 = {a, a, a, a} */
	xorl	%eax, %eax		/* i = 0 */

	/* main loop: 8 doubles per iteration */
	movq	%rdi, %rcx
	andq	$-8, %rcx		/* rcx = n rounded down to multiple of 8 */
	je	.Lcheck4
.Lloop8:
	vmovupd	(%rsi,%rax,8), %ymm2
	vmovupd	32(%rsi,%rax,8), %ymm3
	vmulpd	%ymm1, %ymm2, %ymm2
	vmulpd	%ymm1, %ymm3, %ymm3
	vaddpd	(%rdx,%rax,8), %ymm2, %ymm2
	vaddpd	32(%rdx,%rax,8), %ymm3, %ymm3
	vmovupd	%ymm2, (%rdx,%rax,8)
	vmovupd	%ymm3, 32(%rdx,%rax,8)
	addq	$8, %rax
	cmpq	%rax, %rcx
	jne	.Lloop8

	/* one 4-wide step if (n & 7) >= 4 */
.Lcheck4:
	testq	$4, %rdi
	je	.Ltail
	vmovupd	(%rsi,%rax,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	(%rdx,%rax,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%rdx,%rax,8)
	addq	$4, %rax

	/* scalar tail: 0..3 remaining elements */
.Ltail:
	cmpq	%rdi, %rax
	jae	.Ldone
.Ltail_loop:
	vmovsd	(%rsi,%rax,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	(%rdx,%rax,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx,%rax,8)
	incq	%rax
	cmpq	%rdi, %rax
	jb	.Ltail_loop

.Ldone:
	vzeroupper
	ret
	.size	axpy, .-axpy
	.section	.note.GNU-stack,"",@progbits
