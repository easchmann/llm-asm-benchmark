	.text
	.globl scal
	.type scal, @function
	.p2align 5
scal:
	/*
	 * void scal(long n, double a, double *x)
	 * System V AMD64:  rdi = n, xmm0 = a, rdx = x
	 * x[i] = a * x[i]  for i = 0 .. n-1   (in place)
	 */

	vbroadcastsd %xmm0, %ymm1	/* ymm1 = (a, a, a, a) */

	xorq	%rax, %rax		/* rax = index of first unprocessed elem */

	/* main loop: 8 doubles per iteration (2 x 256-bit) */
	movq	%rdi, %rcx
	shrq	$3, %rcx		/* rcx = n / 8 */
	je	.Lrest

	.p2align 4
.Lloop8:
	vmovupd	(%rdx,%rax,8), %ymm2
	vmovupd	32(%rdx,%rax,8), %ymm3
	vmulpd	%ymm1, %ymm2, %ymm2
	vmulpd	%ymm1, %ymm3, %ymm3
	vmovupd	%ymm2, (%rdx,%rax,8)
	vmovupd	%ymm3, 32(%rdx,%rax,8)
	addq	$8, %rax
	decq	%rcx
	jnz	.Lloop8

	/* one 4-element block, if a multiple of 4 remains */
.Lrest:
	testq	$4, %rdi
	jz	.Ltail
	vmovupd	(%rdx,%rax,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rdx,%rax,8)
	addq	$4, %rax

	/* scalar tail: the remaining n & 3 elements */
.Ltail:
	movq	%rdi, %rcx
	andq	$3, %rcx
	jz	.Ldone

.Lloop1:
	vmovsd	(%rdx,%rax,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx,%rax,8)
	addq	$1, %rax
	decq	%rcx
	jnz	.Lloop1

.Ldone:
	vzeroupper
	ret

	.size scal, .-scal
