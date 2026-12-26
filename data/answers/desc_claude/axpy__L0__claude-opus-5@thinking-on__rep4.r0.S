/* axpy: y[i] = a*x[i] + y[i]  for i in [0, n)
 *
 * System V AMD64 ABI:
 *   rdi  = n      (long)
 *   xmm0 = a      (double)
 *   rsi  = x      (const double *)
 *   rdx  = y      (double *)
 *
 * Uses AVX only (no FMA, no AVX-512).
 */

	.text
	.globl	axpy
	.type	axpy, @function
	.align	16
axpy:
	testq	%rdi, %rdi
	jle	.Ldone

	vbroadcastsd %xmm0, %ymm1	/* ymm1 = {a,a,a,a} */
	xorl	%eax, %eax		/* i = 0 */

	/* ---- main loop: 16 doubles per iteration ---- */
	movq	%rdi, %rcx
	andq	$-16, %rcx		/* rcx = n & ~15 */
	jz	.Lcheck4

	.align	16
.Lloop16:
	vmovupd	(%rsi,%rax,8), %ymm2
	vmovupd	32(%rsi,%rax,8), %ymm3
	vmovupd	64(%rsi,%rax,8), %ymm4
	vmovupd	96(%rsi,%rax,8), %ymm5

	vmulpd	%ymm1, %ymm2, %ymm2
	vmulpd	%ymm1, %ymm3, %ymm3
	vmulpd	%ymm1, %ymm4, %ymm4
	vmulpd	%ymm1, %ymm5, %ymm5

	vaddpd	(%rdx,%rax,8), %ymm2, %ymm2
	vaddpd	32(%rdx,%rax,8), %ymm3, %ymm3
	vaddpd	64(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	96(%rdx,%rax,8), %ymm5, %ymm5

	vmovupd	%ymm2, (%rdx,%rax,8)
	vmovupd	%ymm3, 32(%rdx,%rax,8)
	vmovupd	%ymm4, 64(%rdx,%rax,8)
	vmovupd	%ymm5, 96(%rdx,%rax,8)

	addq	$16, %rax
	cmpq	%rcx, %rax
	jb	.Lloop16

	/* ---- 4 doubles per iteration ---- */
.Lcheck4:
	movq	%rdi, %rcx
	andq	$-4, %rcx		/* rcx = n & ~3 */
	cmpq	%rcx, %rax
	jae	.Ltail

	.align	16
.Lloop4:
	vmovupd	(%rsi,%rax,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	(%rdx,%rax,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%rdx,%rax,8)
	addq	$4, %rax
	cmpq	%rcx, %rax
	jb	.Lloop4

	/* ---- scalar remainder (0..3 elements) ---- */
.Ltail:
	cmpq	%rdi, %rax
	jae	.Ldone

	.align	16
.Ltailloop:
	vmovsd	(%rsi,%rax,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	(%rdx,%rax,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx,%rax,8)
	incq	%rax
	cmpq	%rdi, %rax
	jb	.Ltailloop

.Ldone:
	vzeroupper
	ret

	.size	axpy, .-axpy
	.section	.note.GNU-stack,"",@progbits
