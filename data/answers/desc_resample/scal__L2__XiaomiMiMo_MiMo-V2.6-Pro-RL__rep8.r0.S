	.file	"scal.S"
	.text
	.globl	scal
	.type	scal, @function
	.p2align 4
scal:
	.cfi_startproc
	/*
	 * System V AMD64 ABI:
	 *   n  -> %rdi   (long)
	 *   a  -> %xmm0  (double)
	 *   x  -> %rdx   (double *)
	 *
	 * Computes x[i] = a * x[i] for i = 0 .. n-1, in place.
	 * Only plain multiplies are used (no FMA), so the results are
	 * bit-identical to a scalar reference loop.
	 */

	testq	%rdi, %rdi
	jle	.Ldone			/* nothing to do for n <= 0 */

	vbroadcastsd	%xmm0, %ymm1	/* ymm1 = [a, a, a, a]; %xmm0 keeps a */

	movq	%rdi, %rcx
	andq	$-8, %rcx		/* rcx = n & ~7  (elements in 8-wide part) */
	je	.Ldo4			/* n < 8  -> skip the big loop */

	xorl	%eax, %eax		/* i = 0 */

	.p2align 4
.Lloop8:
	vmovupd	(%rdx,%rax,8), %ymm2
	vmovupd	32(%rdx,%rax,8), %ymm3
	vmulpd	%ymm1, %ymm2, %ymm2
	vmulpd	%ymm1, %ymm3, %ymm3
	vmovupd	%ymm2, (%rdx,%rax,8)
	vmovupd	%ymm3, 32(%rdx,%rax,8)
	addq	$8, %rax
	cmpq	%rcx, %rax
	jb	.Lloop8

.Ldo4:
	/* leftover count = n - rcx, which is 0..7 here */
	movq	%rdi, %r8
	subq	%rcx, %r8
	cmpq	$4, %r8
	jb	.Lscalar_loop
	vmovupd	(%rdx,%rcx,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rdx,%rcx,8)
	addq	$4, %rcx

	.p2align 4
.Lscalar_loop:
	cmpq	%rdi, %rcx
	jae	.Ldone
	vmovsd	(%rdx,%rcx,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx,%rcx,8)
	addq	$1, %rcx
	jmp	.Lscalar_loop

.Ldone:
	vzeroupper			/* avoid AVX/SSE transition penalties */
	ret
	.cfi_endproc
	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
