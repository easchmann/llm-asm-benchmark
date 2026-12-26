	.text
	.globl	axpy
	.type	axpy, @function
axpy:
	/* n in rdi, a in xmm0, x in rsi, y in rdx */
	movq	%rdi, %rax
	andq	$-4, %rax		/* rax = n rounded down to multiple of 4 */
	xorl	%ecx, %ecx		/* rcx = i = 0 */
	vbroadcastsd	%xmm0, %ymm0	/* ymm0 = {a,a,a,a}; low lane still a */

	cmpq	%rax, %rcx
	jae	.Lscalar		/* skip vector part if n < 4 */

	/* vector part: process 4 doubles per iteration */
	.p2align 4
.Lvec:
	vmovupd	(%rsi,%rcx,8), %ymm1	/* load x[i..i+3] */
	vmulpd	%ymm0, %ymm1, %ymm1	/* a * x[i..i+3] */
	vmovupd	(%rdx,%rcx,8), %ymm2	/* load y[i..i+3] */
	vaddpd	%ymm2, %ymm1, %ymm1	/* a*x[i..i+3] + y[i..i+3] */
	vmovupd	%ymm1, (%rdx,%rcx,8)	/* store back to y */
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jb	.Lvec

	/* scalar part: handle the remaining n mod 4 elements */
.Lscalar:
	cmpq	%rdi, %rcx
	jae	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm1	/* load x[i] */
	vmulsd	%xmm0, %xmm1, %xmm1	/* a * x[i] */
	vmovsd	(%rdx,%rcx,8), %xmm2	/* load y[i] */
	vaddsd	%xmm2, %xmm1, %xmm1	/* a*x[i] + y[i] */
	vmovsd	%xmm1, (%rdx,%rcx,8)	/* store back to y[i] */
	incq	%rcx
	jmp	.Lscalar

.Ldone:
	vzeroupper
	ret
	.size	axpy, .-axpy

	.section	.note.GNU-stack,"",@progbits
