/* jacobi1d(tsteps, n, A, B)
 *
 * %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
 *
 * Semantics kept exactly identical to the C source:
 *   sum = (x[i-1] + x[i]) + x[i+1];        (left-to-right add order)
 *   y[i] = sum / 3.0;                      (true IEEE division, no reciprocal)
 * so every stored double is bit-for-bit what the reference produces.
 */

	.text
	.p2align 4

/* SWEEP %src, %dst :
 *     dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0   for i = 1 .. n-2
 *
 * expects: %r8 = n-2 (number of interior elements), %ymm3 = 3.0 broadcast
 * clobbers: %r9, %r10, %r11, %ymm0/%xmm0
 */
	.macro	SWEEP	src, dst
	leaq	8(\src), %r9		/* -> src[i-1] for the first i to process  */
	leaq	8(\dst), %r10		/* -> dst[i]                               */
	movq	%r8, %r11
	shrq	$2, %r11		/* 4 results per vector iteration          */
	jz	2f

	.p2align 4
1:	vmovupd	(%r9), %ymm0		/* src[i-1 .. i+2]                        */
	vaddpd	8(%r9), %ymm0, %ymm0	/* + src[i .. i+3]  (lanes independent)   */
	vaddpd	16(%r9), %ymm0, %ymm0	/* + src[i+1 .. i+4]                      */
	vdivpd	%ymm3, %ymm0, %ymm0	/* / 3.0                                  */
	vmovupd	%ymm0, (%r10)		/* dst[i .. i+3]                          */
	addq	$32, %r9
	addq	$32, %r10
	decq	%r11
	jnz	1b

2:	movq	%r8, %r11
	andl	$3, %r11d		/* remaining 1..3 elements                 */
	jz	4f

	.p2align 4
3:	vmovsd	(%r9), %xmm0		/* src[i-1]                               */
	vaddsd	8(%r9), %xmm0, %xmm0	/* + src[i]                               */
	vaddsd	16(%r9), %xmm0, %xmm0	/* + src[i+1]                             */
	vdivsd	%xmm3, %xmm0, %xmm0	/* / 3.0                                  */
	vmovsd	%xmm0, (%r10)		/* dst[i]                                 */
	addq	$8, %r9
	addq	$8, %r10
	decq	%r11
	jnz	3b
4:
	.endm

	.globl	jacobi1d
	.type	jacobi1d, @function
jacobi1d:
	vbroadcastsd	.LC3(%rip), %ymm3	/* 3.0 in all four lanes (low lane for scalar) */
	leaq	-2(%rsi), %r8		/* interior element count = n-2            */
	testq	%rdi, %rdi
	jle	.Ldone

	.p2align 4
.Louter:
	SWEEP	%rdx, %rcx		/* B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0   */
	SWEEP	%rcx, %rdx		/* A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0   */
	decq	%rdi
	jnz	.Louter

.Ldone:
	vzeroupper			/* clean AVX state for the caller          */
	ret
	.size	jacobi1d, .-jacobi1d

	.section	.rodata
	.align	8
.LC3:	.double	3.0

	.section	.note.GNU-stack,"",@progbits
