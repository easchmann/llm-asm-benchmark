/* jacobi1d: void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64:
 *   rdi = tsteps
 *   rsi = n
 *   rdx = A
 *   rcx = B
 *
 * repeat tsteps times:
 *     for i in 1..n-2:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3
 *     for i in 1..n-2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3
 *
 * Each sweep reads only from one array and writes only to the other
 * (and the arrays do not overlap), so each sweep is fully vectorizable.
 * The division by 3 is performed with a real IEEE divide so that the
 * results match the scalar C code bit for bit.
 */

	.section .rodata
	.align	8
.LC_three:
	.double	3.0

	.text
	.globl	jacobi1d
	.type	jacobi1d, @function

/* One sweep: dst[i] = (src[i-1] + src[i] + src[i+1]) / 3, i = 1 .. n-2
 * Uses: rax, r9, r10 (clobbered), r8 = n-2 (element count), ymm15 = {3,3,3,3}
 */
.macro SWEEP src, dst
	lea	8(\src), %rax		/* &src[1] */
	lea	8(\dst), %r9		/* &dst[1] */
	mov	%r8, %r10		/* remaining elements */

	cmp	$8, %r10
	jb	2f
	/* ---- 8 doubles per iteration ---- */
1:
	vmovupd	-8(%rax), %ymm0		/* src[i-1 .. i+2] */
	vmovupd	(%rax), %ymm1		/* src[i   .. i+3] */
	vmovupd	8(%rax), %ymm2		/* src[i+1 .. i+4] */
	vmovupd	24(%rax), %ymm3		/* src[i+3 .. i+6] */
	vmovupd	32(%rax), %ymm4		/* src[i+4 .. i+7] */
	vmovupd	40(%rax), %ymm5		/* src[i+5 .. i+8] */
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm3, %ymm3
	vdivpd	%ymm15, %ymm0, %ymm0
	vdivpd	%ymm15, %ymm3, %ymm3
	vmovupd	%ymm0, (%r9)
	vmovupd	%ymm3, 32(%r9)
	add	$64, %rax
	add	$64, %r9
	sub	$8, %r10
	cmp	$8, %r10
	jae	1b
2:
	/* ---- 4 doubles ---- */
	cmp	$4, %r10
	jb	3f
	vmovupd	-8(%rax), %ymm0
	vmovupd	(%rax), %ymm1
	vmovupd	8(%rax), %ymm2
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vdivpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%r9)
	add	$32, %rax
	add	$32, %r9
	sub	$4, %r10
3:
	/* ---- scalar remainder (0..3 elements) ---- */
	test	%r10, %r10
	jz	5f
4:
	vmovsd	-8(%rax), %xmm0
	vaddsd	(%rax), %xmm0, %xmm0
	vaddsd	8(%rax), %xmm0, %xmm0
	vdivsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r9)
	add	$8, %rax
	add	$8, %r9
	dec	%r10
	jnz	4b
5:
.endm

jacobi1d:
	.cfi_startproc

	test	%rdi, %rdi		/* tsteps <= 0 -> nothing to do */
	jle	.Lret

	mov	%rsi, %r8
	sub	$2, %r8			/* number of interior points = n-2 */
	jle	.Lret			/* n < 3 : nothing to do */

	vbroadcastsd .LC_three(%rip), %ymm15

.Louter:
	SWEEP	%rdx, %rcx		/* B[i] = (A[i-1]+A[i]+A[i+1])/3 */
	SWEEP	%rcx, %rdx		/* A[i] = (B[i-1]+B[i]+B[i+1])/3 */
	dec	%rdi
	jnz	.Louter

	vzeroupper
.Lret:
	ret
	.cfi_endproc
	.size	jacobi1d, .-jacobi1d

	.section .note.GNU-stack,"",@progbits
