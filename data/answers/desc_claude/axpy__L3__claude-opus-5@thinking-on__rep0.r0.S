/* axpy: y[i] = a * x[i] + y[i]
 *
 * System V AMD64 calling convention:
 *   rdi  = n      (long, number of elements, n >= 1)
 *   xmm0 = a      (double scalar)
 *   rsi  = x      (const double *)
 *   rdx  = y      (double *, in/out)
 *
 * Uses AVX/AVX2 only (no FMA, no AVX-512).
 */

	.text
	.globl	axpy
	.type	axpy, @function
axpy:
	testq	%rdi, %rdi
	jle	.Lret			/* nothing to do for n <= 0 */

	vbroadcastsd %xmm0, %ymm1	/* ymm1 = { a, a, a, a }  (AVX2) */
	xorl	%eax, %eax		/* i = 0 */

	/* ---- main loop: 16 doubles per iteration ---- */
	leaq	-16(%rdi), %r8		/* r8 = n - 16 */
	testq	%r8, %r8
	js	.Lcheck4		/* n < 16 */

	.p2align 4
.Lloop16:
	vmovupd	  (%rsi,%rax,8), %ymm2
	vmovupd	32(%rsi,%rax,8), %ymm3
	vmovupd	64(%rsi,%rax,8), %ymm4
	vmovupd	96(%rsi,%rax,8), %ymm5

	vmulpd	%ymm1, %ymm2, %ymm2
	vmulpd	%ymm1, %ymm3, %ymm3
	vmulpd	%ymm1, %ymm4, %ymm4
	vmulpd	%ymm1, %ymm5, %ymm5

	vaddpd	  (%rdx,%rax,8), %ymm2, %ymm2
	vaddpd	32(%rdx,%rax,8), %ymm3, %ymm3
	vaddpd	64(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	96(%rdx,%rax,8), %ymm5, %ymm5

	vmovupd	%ymm2,   (%rdx,%rax,8)
	vmovupd	%ymm3, 32(%rdx,%rax,8)
	vmovupd	%ymm4, 64(%rdx,%rax,8)
	vmovupd	%ymm5, 96(%rdx,%rax,8)

	addq	$16, %rax
	cmpq	%r8, %rax
	jle	.Lloop16

	/* ---- tail: 4 doubles per iteration ---- */
.Lcheck4:
	leaq	-4(%rdi), %r8		/* r8 = n - 4 */
	cmpq	%r8, %rax
	jg	.Lcheck1

	.p2align 4
.Lloop4:
	vmovupd	(%rsi,%rax,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	(%rdx,%rax,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%rdx,%rax,8)
	addq	$4, %rax
	cmpq	%r8, %rax
	jle	.Lloop4

	/* ---- scalar remainder ---- */
.Lcheck1:
	cmpq	%rdi, %rax
	jge	.Lfini

	.p2align 4
.Lloop1:
	vmovsd	(%rsi,%rax,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	(%rdx,%rax,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx,%rax,8)
	incq	%rax
	cmpq	%rdi, %rax
	jl	.Lloop1

.Lfini:
	vzeroupper
.Lret:
	ret
	.size	axpy, .-axpy
	.section	.note.GNU-stack,"",@progbits
