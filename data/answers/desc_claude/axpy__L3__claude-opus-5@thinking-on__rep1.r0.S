/* call-id: 916766 */
/* void axpy(long n, double a, const double *x, double *y)
 *   rdi = n, xmm0 = a, rsi = x, rdx = y
 *   y[i] += a * x[i]
 */
	.text
	.globl	axpy
	.type	axpy, @function
	.p2align 4
axpy:
	testq	%rdi, %rdi
	jle	.Ldone

	vbroadcastsd %xmm0, %ymm1	/* ymm1 = { a, a, a, a } */
	xorq	%rax, %rax		/* i = 0 */

	movq	%rdi, %rcx
	andq	$-16, %rcx		/* main loop bound (multiple of 16) */
	jz	.Ltail4_setup

	.p2align 4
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

.Ltail4_setup:
	movq	%rdi, %rcx
	andq	$-4, %rcx		/* bound for 4-wide loop */
	cmpq	%rcx, %rax
	jae	.Ltail1_setup

	.p2align 4
.Lloop4:
	vmulpd	(%rsi,%rax,8), %ymm1, %ymm2
	vaddpd	(%rdx,%rax,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%rdx,%rax,8)
	addq	$4, %rax
	cmpq	%rcx, %rax
	jb	.Lloop4

.Ltail1_setup:
	cmpq	%rdi, %rax
	jae	.Lend

	.p2align 4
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
