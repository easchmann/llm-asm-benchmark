	.text
	.globl	jacobi1d
	.type	jacobi1d, @function
/* void jacobi1d(long tsteps, long n, double *A, double *B)
 * rdi = tsteps, rsi = n, rdx = A, rcx = B
 */
jacobi1d:
	leaq	-2(%rsi), %r8			/* r8 = n - 2 = number of interior points */
	movq	%r8, %r9
	shrq	$2, %r9				/* r9 = number of 4-wide vector iterations */
	andq	$3, %r8				/* r8 = scalar remainder */
	vbroadcastsd .LC3(%rip), %ymm3		/* ymm3 = {3.0, 3.0, 3.0, 3.0} */

.Ltsteps:
	/* ---- sweep 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3, i = 1 .. n-2 ---- */
	movq	%rdx, %rax			/* rax = &A[i-1] */
	leaq	8(%rcx), %r11			/* r11 = &B[i]   */
	movq	%r9, %r10
	testq	%r10, %r10
	je	2f
1:
	vmovupd	(%rax), %ymm0			/* A[i-1 .. i+2] */
	vaddpd	8(%rax), %ymm0, %ymm0		/* + A[i .. i+3] */
	vaddpd	16(%rax), %ymm0, %ymm0		/* + A[i+1 .. i+4] */
	vdivpd	%ymm3, %ymm0, %ymm0
	vmovupd	%ymm0, (%r11)			/* -> B[i .. i+3] */
	addq	$32, %rax
	addq	$32, %r11
	decq	%r10
	jne	1b
2:
	movq	%r8, %r10
	testq	%r10, %r10
	je	4f
3:
	vmovsd	(%rax), %xmm0
	vaddsd	8(%rax), %xmm0, %xmm0
	vaddsd	16(%rax), %xmm0, %xmm0
	vdivsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11)
	addq	$8, %rax
	addq	$8, %r11
	decq	%r10
	jne	3b
4:
	/* ---- sweep 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3, i = 1 .. n-2 ---- */
	movq	%rcx, %rax			/* rax = &B[i-1] */
	leaq	8(%rdx), %r11			/* r11 = &A[i]   */
	movq	%r9, %r10
	testq	%r10, %r10
	je	6f
5:
	vmovupd	(%rax), %ymm0
	vaddpd	8(%rax), %ymm0, %ymm0
	vaddpd	16(%rax), %ymm0, %ymm0
	vdivpd	%ymm3, %ymm0, %ymm0
	vmovupd	%ymm0, (%r11)
	addq	$32, %rax
	addq	$32, %r11
	decq	%r10
	jne	5b
6:
	movq	%r8, %r10
	testq	%r10, %r10
	je	8f
7:
	vmovsd	(%rax), %xmm0
	vaddsd	8(%rax), %xmm0, %xmm0
	vaddsd	16(%rax), %xmm0, %xmm0
	vdivsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11)
	addq	$8, %rax
	addq	$8, %r11
	decq	%r10
	jne	7b
8:
	decq	%rdi
	jne	.Ltsteps

	vzeroupper
	ret
	.size	jacobi1d, .-jacobi1d

	.section	.rodata
	.align 8
.LC3:
	.double	3.0

	.section	.note.GNU-stack,"",@progbits
