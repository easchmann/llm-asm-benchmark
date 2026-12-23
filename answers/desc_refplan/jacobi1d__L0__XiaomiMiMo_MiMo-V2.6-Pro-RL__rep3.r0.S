/*
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * System V ABI: rdi = tsteps, rsi = n, rdx = A, rcx = B.
 *
 * Implementation: each full time step is done as two "half-steps"; a
 * half-step reads from src (=	rdx) and writes into dst (= rcx), then the
 * two pointers are swapped.  The first half-step is A -> B, the second
 * B -> A, so after an even number of half-steps the pointers are back to
 * their original arrays.
 *
 * Vector part: 4 elements per iteration (AVX, 256 bit), scalar tail for
 * the remaining interior elements.  Only indices 1 .. n-2 are written,
 * indices n-1 read at most.
 */

	.text
	.globl	jacobi1d
	.type	jacobi1d, @function
	.p2align 4,,15
jacobi1d:
	testq	%rdi, %rdi
	jle	.Lbye

	leaq	(%rdi,%rdi), %rdi		/* half-steps = 2*tsteps */

	leaq	-2(%rsi), %r11			/* n-2                */
	andq	$-4, %r11			/* (n-2) & -4         */
	incq	%r11				/* + 1                */
	movq	%r11, %r8			/* r8 = 1+((n-2)&-4)  */

	decq	%rsi				/* n-1                */
	movq	%rsi, %r9			/* r9 = n-1           */

	vbroadcastsd .Lthree(%rip), %ymm2	/* 3.0 in all 4 lanes */

	.p2align 4
.Lhalf:
	movq	$1, %rax			/* i = 1              */

	.p2align 4
.Lvec:
	cmpq	%r8, %rax
	jge	.Lscalar

	vmovupd	-8(%rdx,%rax,8), %ymm0		/* src[i-1 .. i+2]    */
	vmovupd	(%rdx,%rax,8), %ymm1		/* src[i   .. i+3]    */
	vaddpd	%ymm1, %ymm0, %ymm0		/* a + b              */
	vmovupd	8(%rdx,%rax,8), %ymm1		/* src[i+1 .. i+4]    */
	vaddpd	%ymm1, %ymm0, %ymm0		/* (a + b) + c        */
	vdivpd	%ymm2, %ymm0, %ymm0		/* / 3.0              */
	vmovupd	%ymm0, (%rcx,%rax,8)		/* dst[i .. i+3]      */
	addq	$4, %rax
	jmp	.Lvec

	.p2align 4
.Lscalar:
	cmpq	%r9, %rax
	jge	.Lswap

	vmovsd	-8(%rdx,%rax,8), %xmm0		/* src[i-1]           */
	vmovsd	(%rdx,%rax,8), %xmm1		/* src[i]             */
	vaddsd	%xmm1, %xmm0, %xmm0		/* src[i-1] + src[i]  */
	vmovsd	8(%rdx,%rax,8), %xmm1		/* src[i+1]           */
	vaddsd	%xmm1, %xmm0, %xmm0		/* + src[i+1]         */
	vdivsd	%xmm2, %xmm0, %xmm0		/* / 3.0              */
	vmovsd	%xmm0, (%rcx,%rax,8)		/* dst[i]             */
	incq	%rax
	jmp	.Lscalar

.Lswap:
	movq	%rdx, %r10			/* swap src and dst   */
	movq	%rcx, %rdx
	movq	%r10, %rcx
	decq	%rdi				/* next half-step     */
	jg	.Lhalf

.Lbye:
	vzeroupper
	ret
	.size	jacobi1d, .-jacobi1d

	.section .rodata
	.p2align 5
.Lthree:
	.double 3.0

	.section .note.GNU-stack,"",@progbits
