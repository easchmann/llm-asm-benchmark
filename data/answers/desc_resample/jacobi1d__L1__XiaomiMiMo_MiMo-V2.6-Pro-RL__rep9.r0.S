/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64 calling convention:
 *     %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
 *
 * Per timestep (indices 0 and n-1 are fixed boundaries and are never written):
 *     B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0   for 1 <= i <= n-2
 *     A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0   for 1 <= i <= n-2
 *
 * The element loop is 4-way vectorised with 256-bit AVX packed doubles
 * (the three loads are taken from src[i-1], src[i], src[i+1] and the sums are
 * evaluated in the natural left-to-right order ((l + c) + r), matching the
 * scalar computation bit for bit).  A scalar loop covers the remaining 0..3
 * elements.  No function calls, no AVX-512.
 */

	.text

/*
 * One sweep: for i = 1 .. n-2 compute dst[i] = (src[i-1] + src[i] + src[i+1]) / 3
 * \src and \dst are register operands; \src is read-only, \dst is written at
 * indices 1..n-2 only.
 * Clobbers: %rax, %r10, %r11, %ymm0-%ymm3, %xmm0, %xmm3
 */
	.macro	DO_PASS src, dst

	movq	%rsi, %rax
	subq	$2, %rax			/* %rax = niter = n-2   (elements to write) */
	movq	%rax, %r10
	shrq	$2, %r10			/* %r10 = niter / 4     (vector iterations) */
	andq	$3, %rax
	movq	%rax, %r11			/* %r11 = niter % 4     (scalar tail)       */

	vmovupd	.LC3(%rip), %ymm3		/* ymm3 = [3.0 3.0 3.0 3.0]                  */

	xorl	%eax, %eax			/* %rax = 32*j, byte offset of group j       */
	testq	%r10, %r10
	jle	2f

	.p2align 4
1:	/* vector loop: i = 4j+1 .. 4j+4  (writes dst[i .. i+3]) */
	vmovupd	(\src, %rax), %ymm0		/* src[i-1 .. i+2] */
	vmovupd	8(\src, %rax), %ymm1		/* src[i   .. i+3] */
	vmovupd	16(\src, %rax), %ymm2		/* src[i+1 .. i+4] */
	vaddpd	%ymm1, %ymm0, %ymm0		/* (l + c)         */
	vaddpd	%ymm2, %ymm0, %ymm0		/* ((l + c) + r)   */
	vdivpd	%ymm3, %ymm0, %ymm0		/* / 3.0           */
	vmovupd	%ymm0, 8(\dst, %rax)
	addq	$32, %rax
	decq	%r10
	jnz	1b
2:
	testq	%r11, %r11
	jle	4f

	.p2align 4
3:	/* scalar tail for the last (n-2)%4 elements */
	vmovsd	(\src, %rax), %xmm0		/* l */
	vaddsd	8(\src, %rax), %xmm0, %xmm0	/* l + c */
	vaddsd	16(\src, %rax), %xmm0, %xmm0	/* (l + c) + r */
	vdivsd	%xmm3, %xmm0, %xmm0		/* / 3.0 */
	vmovsd	%xmm0, 8(\dst, %rax)
	addq	$8, %rax
	decq	%r11
	jnz	3b
4:
	.endm

	.p2align 4
	.globl	jacobi1d
	.type	jacobi1d, @function
jacobi1d:
	testq	%rdi, %rdi			/* tsteps >= 1 by contract        */
	jle	.Lret
	cmpq	$3, %rsi			/* n >= 3 by contract             */
	jl	.Lret

	.p2align 4
.Ltstep:
	DO_PASS	%rdx, %rcx			/* B[i] = (A[i-1] + A[i] + A[i+1]) / 3 */
	DO_PASS	%rcx, %rdx			/* A[i] = (B[i-1] + B[i] + B[i+1]) / 3 */
	decq	%rdi
	jnz	.Ltstep

.Lret:
	vzeroupper
	ret
	.size	jacobi1d, .-jacobi1d

	.section	.rodata
	.align	32
.LC3:
	.double	3.0
	.double	3.0
	.double	3.0
	.double	3.0
	.double	3.0				/* padding / safety */

	.section	.note.GNU-stack,"",@progbits
