	.text
	.globl	jacobi1d
	.type	jacobi1d, @function
	.p2align 4
jacobi1d:
	/* System V: tsteps in rdi, n in rsi, A in rdx, B in rcx */
	leaq	(%rdi,%rdi), %rdi		/* rdi = 2 * tsteps (half-steps) */

	leaq	-2(%rsi), %rax
	andq	$-4, %rax
	leaq	1(%rax), %r8			/* r8 = 1 + ((n-2) & -4), end of vector part */
	leaq	-1(%rsi), %r9			/* r9 = n-1, end of interior (exclusive) */

	vbroadcastsd .LC0(%rip), %ymm2		/* ymm2 = 3.0 3.0 3.0 3.0 (xmm2 lane 0 = 3.0) */

.Lhalf_step:
	/* rdx = source, rcx = destination; first pass A -> B */
	movq	$1, %rax			/* i = 1 */

.Lvec_loop:
	cmpq	%r8, %rax
	jge	.Lscalar_loop			/* stops with i == r8 exactly */
	/*
	 * lane l of the three loads holds src[i+l-1], src[i+l], src[i+l+1],
	 * so the lane-wise order is (src[i+l-1] + src[i+l]) + src[i+l+1]
	 * -- identical to the scalar order below.
	 */
	vmovupd	-8(%rdx,%rax,8), %ymm0		/* src[i-1 .. i+2] */
	vmovupd	(%rdx,%rax,8), %ymm1		/* src[i   .. i+3] */
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	8(%rdx,%rax,8), %ymm1		/* src[i+1 .. i+4] */
	vaddpd	%ymm1, %ymm0, %ymm0
	vdivpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm0, (%rcx,%rax,8)		/* dst[i .. i+3] */
	addq	$4, %rax
	jmp	.Lvec_loop

.Lscalar_loop:
	cmpq	%r9, %rax
	jge	.Lswap
	vmovsd	-8(%rdx,%rax,8), %xmm0		/* src[i-1] */
	vaddsd	(%rdx,%rax,8), %xmm0, %xmm0
	vaddsd	8(%rdx,%rax,8), %xmm0, %xmm0
	vdivsd	%xmm2, %xmm0, %xmm0		/* / 3.0 */
	vmovsd	%xmm0, (%rcx,%rax,8)		/* dst[i] */
	incq	%rax
	jmp	.Lscalar_loop

.Lswap:
	movq	%rdx, %r10
	movq	%rcx, %rdx
	movq	%r10, %rcx			/* src <-> dst */
	decq	%rdi
	jg	.Lhalf_step

	vzeroupper
	ret
	.size	jacobi1d, .-jacobi1d

	.section .rodata
	.balign 8
.LC0:
	.double 3.0

	.section .note.GNU-stack,"",@progbits
