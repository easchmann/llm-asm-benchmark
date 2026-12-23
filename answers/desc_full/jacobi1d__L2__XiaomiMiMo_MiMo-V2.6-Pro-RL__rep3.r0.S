/*
 * jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64 ABI:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * for t = 1 .. tsteps:
 *     B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for i = 1 .. n-2
 *     A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for i = 1 .. n-2
 *
 * Elements 0 and n-1 of both arrays are boundary values and are never written.
 * Interior points are processed 4-wide with 256-bit AVX vectors, with a scalar
 * tail for the remaining L % 4 points (L = n-2).  IEEE double division by 3 is
 * used, so the results match a straightforward C implementation bit for bit.
 */

	.section	.rodata
	.p2align	5
.LC_three:
	.double	3.0, 3.0, 3.0, 3.0

	.text
	.p2align	5
	.globl	jacobi1d
	.type	jacobi1d, @function
jacobi1d:
	cmpq	$3, %rsi			/* need n >= 3, nothing to do otherwise */
	jl	.Ldone
	testq	%rdi, %rdi			/* tsteps <= 0 -> nothing to do */
	jle	.Ldone

	vmovapd	.LC_three(%rip), %ymm15		/* four 3.0 values */

	.p2align	4
.Ltstep:
	/* ================= pass 1: B[i] = (A[i-1]+A[i]+A[i+1])/3 ================= */
	movq	%rsi, %r8
	subq	$2, %r8				/* r8 = L = n-2 */
	movq	%r8, %r9
	shrq	$2, %r9				/* r9 = L/4 vector iterations */
	je	.Lp1tail
	movq	%rdx, %rax			/* read ptr  -> &A[i-1] */
	leaq	8(%rcx), %r10			/* write ptr -> &B[i]   */
.Lp1vec:
	vmovupd	(%rax), %ymm0			/* A[i-1 .. i+2] */
	vmovupd	8(%rax), %ymm1			/* A[i   .. i+3] */
	vmovupd	16(%rax), %ymm2			/* A[i+1 .. i+4] */
	vaddpd	%ymm1, %ymm0, %ymm3		/* (A[i-1]+A[i]) */
	vaddpd	%ymm2, %ymm3, %ymm3		/* + A[i+1] */
	vdivpd	%ymm15, %ymm3, %ymm3		/* / 3 */
	vmovupd	%ymm3, (%r10)
	addq	$32, %rax
	addq	$32, %r10
	decq	%r9
	jne	.Lp1vec

.Lp1tail:
	movq	%rsi, %r8
	subq	$2, %r8
	movq	%r8, %r11
	andq	$3, %r8				/* remaining elements */
	jz	.Lpass2
	andq	$-4, %r11			/* elements already done */
	leaq	(%rdx,%r11,8), %rax
	leaq	8(%rcx,%r11,8), %r10
.Lp1scl:
	vmovsd	(%rax), %xmm0
	vaddsd	8(%rax), %xmm0, %xmm0
	vaddsd	16(%rax), %xmm0, %xmm0
	vdivsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r10)
	addq	$8, %rax
	addq	$8, %r10
	decq	%r8
	jne	.Lp1scl

.Lpass2:
	/* ================= pass 2: A[i] = (B[i-1]+B[i]+B[i+1])/3 ================= */
	movq	%rsi, %r8
	subq	$2, %r8
	movq	%r8, %r9
	shrq	$2, %r9
	je	.Lp2tail
	movq	%rcx, %rax			/* read ptr  -> &B[i-1] */
	leaq	8(%rdx), %r10			/* write ptr -> &A[i]   */
.Lp2vec:
	vmovupd	(%rax), %ymm0
	vmovupd	8(%rax), %ymm1
	vmovupd	16(%rax), %ymm2
	vaddpd	%ymm1, %ymm0, %ymm3
	vaddpd	%ymm2, %ymm3, %ymm3
	vdivpd	%ymm15, %ymm3, %ymm3
	vmovupd	%ymm3, (%r10)
	addq	$32, %rax
	addq	$32, %r10
	decq	%r9
	jne	.Lp2vec

.Lp2tail:
	movq	%rsi, %r8
	subq	$2, %r8
	movq	%r8, %r11
	andq	$3, %r8
	jz	.Lnext
	andq	$-4, %r11
	leaq	(%rcx,%r11,8), %rax
	leaq	8(%rdx,%r11,8), %r10
.Lp2scl:
	vmovsd	(%rax), %xmm0
	vaddsd	8(%rax), %xmm0, %xmm0
	vaddsd	16(%rax), %xmm0, %xmm0
	vdivsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r10)
	addq	$8, %rax
	addq	$8, %r10
	decq	%r8
	jne	.Lp2scl

.Lnext:
	decq	%rdi
	jne	.Ltstep

.Ldone:
	vzeroupper
	ret
	.size	jacobi1d, .-jacobi1d
