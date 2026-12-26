	.text
	.globl	jacobi1d
	.type	jacobi1d, @function
jacobi1d:
	addq	%rdi, %rdi			/* rdi = 2 * tsteps: number of half-steps */
	leaq	-1(%rsi), %r9			/* r9 = n - 1: end of interior */
	leaq	-2(%rsi), %r8			/* r8 = n - 2: interior element count */
	andq	$-4, %r8
	incq	%r8				/* r8 = 1 + ((n - 2) & -4): end of vector part */
	vbroadcastsd	.LC3(%rip), %ymm2	/* ymm2 = {3.0, 3.0, 3.0, 3.0} */

.halfstep:
	movl	$1, %eax			/* i = 1 */

	/* vector part: four interior elements per iteration */
.vector:
	cmpq	%r8, %rax
	jge	.scalar
	vmovupd	-8(%rdx,%rax,8), %ymm0		/* src[i-1 .. i+2] */
	vaddpd	(%rdx,%rax,8), %ymm0, %ymm0	/* + src[i .. i+3] */
	vaddpd	8(%rdx,%rax,8), %ymm0, %ymm0	/* + src[i+1 .. i+4] */
	vdivpd	%ymm2, %ymm0, %ymm0		/* / 3.0 */
	vmovupd	%ymm0, (%rcx,%rax,8)		/* dst[i .. i+3] */
	addq	$4, %rax
	jmp	.vector

	/* scalar remainder */
.scalar:
	cmpq	%r9, %rax
	jge	.swap
	vmovsd	-8(%rdx,%rax,8), %xmm0		/* src[i-1] */
	vaddsd	(%rdx,%rax,8), %xmm0, %xmm0	/* + src[i] */
	vaddsd	8(%rdx,%rax,8), %xmm0, %xmm0	/* + src[i+1] */
	vdivsd	%xmm2, %xmm0, %xmm0		/* / 3.0 */
	vmovsd	%xmm0, (%rcx,%rax,8)		/* dst[i] */
	incq	%rax
	jmp	.scalar

.swap:
	xchgq	%rdx, %rcx			/* next half-step goes the other way */
	decq	%rdi
	jnz	.halfstep

	vzeroupper
	ret
	.size	jacobi1d, .-jacobi1d

	.section	.rodata.cst8,"aM",@progbits,8
	.align 8
.LC3:
	.double	3.0
