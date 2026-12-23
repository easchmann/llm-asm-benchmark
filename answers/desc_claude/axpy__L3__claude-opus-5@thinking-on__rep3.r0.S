/* axpy: y[i] = a*x[i] + y[i], i = 0..n-1
 *
 * System V AMD64 calling convention:
 *   rdi  = n      (long, element count)
 *   xmm0 = a      (double scalar)
 *   rsi  = x      (const double *)
 *   rdx  = y      (double *, in/out)
 *
 * Uses SSE2/AVX/AVX2 only (no FMA, no AVX-512).
 */

	.text
	.globl	axpy
	.type	axpy, @function
	.align	16
axpy:
	testq	%rdi, %rdi
	jle	.Ldone			/* nothing to do (defensive; n >= 1) */

	vbroadcastsd %xmm0, %ymm1	/* ymm1 = { a, a, a, a } */
	xorq	%rax, %rax		/* i = 0 */

	/* ---- main loop: 16 elements (128 bytes) per iteration ---- */
	movq	%rdi, %rcx
	andq	$-16, %rcx		/* rcx = n & ~15 */
	jz	.Ltail4

	.align	16
.Lloop16:
	vmulpd	  (%rsi,%rax,8), %ymm1, %ymm2
	vmulpd	32(%rsi,%rax,8), %ymm1, %ymm3
	vmulpd	64(%rsi,%rax,8), %ymm1, %ymm4
	vmulpd	96(%rsi,%rax,8), %ymm1, %ymm5

	vaddpd	  (%rdx,%rax,8), %ymm2, %ymm2
	vaddpd	32(%rdx,%rax,8), %ymm3, %ymm3
	vaddpd	64(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	96(%rdx,%rax,8), %ymm5, %ymm5

	vmovupd	%ymm2,   (%rdx,%rax,8)
	vmovupd	%ymm3, 32(%rdx,%rax,8)
	vmovupd	%ymm4, 64(%rdx,%rax,8)
	vmovupd	%ymm5, 96(%rdx,%rax,8)

	addq	$16, %rax
	cmpq	%rcx, %rax
	jb	.Lloop16

	/* ---- 4 elements (32 bytes) per iteration ---- */
.Ltail4:
	movq	%rdi, %rcx
	andq	$-4, %rcx		/* rcx = n & ~3 */
	cmpq	%rcx, %rax
	jae	.Ltail1

	.align	16
.Lloop4:
	vmulpd	(%rsi,%rax,8), %ymm1, %ymm2
	vaddpd	(%rdx,%rax,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%rdx,%rax,8)
	addq	$4, %rax
	cmpq	%rcx, %rax
	jb	.Lloop4

	/* ---- scalar remainder (0..3 elements) ---- */
.Ltail1:
	cmpq	%rdi, %rax
	jae	.Lend

	.align	16
.Lloop1:
	vmulsd	(%rsi,%rax,8), %xmm0, %xmm2
	vaddsd	(%rdx,%rax,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx,%rax,8)
	addq	$1, %rax
	cmpq	%rdi, %rax
	jb	.Lloop1

.Lend:
	vzeroupper
.Ldone:
	ret

	.size	axpy, .-axpy
	.section	.note.GNU-stack,"",@progbits
