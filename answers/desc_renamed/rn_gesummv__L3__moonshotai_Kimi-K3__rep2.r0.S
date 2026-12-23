/* void combo_matvec(double *out, const double *Q, double b2, long n,
 *                   double *work, const double *P, double a1, const double *xv)
 *
 * Computes  out = a1 * (P * xv) + b2 * (Q * xv).
 * P and Q are n x n, column-major: element (i,j) is at index j*n + i.
 *
 * System V AMD64 argument registers:
 *   rdi = out, rsi = Q, xmm0 = b2, rdx = n,
 *   rcx = work (not needed), r8 = P, xmm1 = a1, r9 = xv
 *
 * Method: accumulate by columns (contiguous in memory):
 *   accP(i) = sum_j P[i + j*n] * xv[j]
 *   accQ(i) = sum_j Q[i + j*n] * xv[j]
 *   out(i)  = a1*accP(i) + b2*accQ(i)
 *
 * Rows are processed in blocks of 16 (8 YMM accumulators), then 4,
 * then a scalar remainder.  Only SSE2/AVX/AVX2 encodings are used.
 */
	.text
	.globl	combo_matvec
	.type	combo_matvec, @function
combo_matvec:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Broadcast b2 (xmm0) into ymm15 and a1 (xmm1) into ymm14. */
	vpermilpd	$0, %xmm0, %xmm15	/* [b2, b2]              */
	vinsertf128	$1, %xmm15, %ymm15, %ymm15 /* [b2, b2, b2, b2]   */
	vpermilpd	$0, %xmm1, %xmm14	/* [a1, a1]              */
	vinsertf128	$1, %xmm14, %ymm14, %ymm14 /* [a1, a1, a1, a1]   */

	movq	%rdx, %rbx
	shlq	$3, %rbx		/* rbx = 8*n, column stride in bytes */

	xorq	%r10, %r10		/* r10 = i0: first row of current block */
	movq	%rdi, %r15		/* r15 = &out[i0] */

/*--------------------------------------------------------------------*/
/* Blocks of 16 rows: ymm0-3 = accP, ymm4-7 = accQ                    */
/*--------------------------------------------------------------------*/
.Lblk16:
	movq	%rdx, %rax
	subq	%r10, %rax		/* rows remaining */
	cmpq	$16, %rax
	jl	.Lblk4

	movq	%r10, %rax
	shlq	$3, %rax
	leaq	(%r8,%rax), %r12	/* &P[i0 + j*n], advances by stride */
	leaq	(%rsi,%rax), %r13	/* &Q[i0 + j*n], advances by stride */
	movq	%r9, %r14		/* &xv[j] */
	movq	%rdx, %r11		/* column counter j = n .. 1 */

	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm4, %ymm4, %ymm4
	vxorpd	%ymm5, %ymm5, %ymm5
	vxorpd	%ymm6, %ymm6, %ymm6
	vxorpd	%ymm7, %ymm7, %ymm7

	.p2align 4
.Lcol16:
	vbroadcastsd (%r14), %ymm12	/* t = xv[j] */

	vmulpd	0(%r12), %ymm12, %ymm8
	vaddpd	%ymm8, %ymm0, %ymm0
	vmulpd	32(%r12), %ymm12, %ymm9
	vaddpd	%ymm9, %ymm1, %ymm1
	vmulpd	64(%r12), %ymm12, %ymm10
	vaddpd	%ymm10, %ymm2, %ymm2
	vmulpd	96(%r12), %ymm12, %ymm11
	vaddpd	%ymm11, %ymm3, %ymm3

	vmulpd	0(%r13), %ymm12, %ymm8
	vaddpd	%ymm8, %ymm4, %ymm4
	vmulpd	32(%r13), %ymm12, %ymm9
	vaddpd	%ymm9, %ymm5, %ymm5
	vmulpd	64(%r13), %ymm12, %ymm10
	vaddpd	%ymm10, %ymm6, %ymm6
	vmulpd	96(%r13), %ymm12, %ymm11
	vaddpd	%ymm11, %ymm7, %ymm7

	addq	%rbx, %r12
	addq	%rbx, %r13
	addq	$8, %r14
	decq	%r11
	jnz	.Lcol16

	/* out[i0..i0+15] = a1*accP + b2*accQ */
	vmulpd	%ymm14, %ymm0, %ymm0
	vmulpd	%ymm15, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	vmovupd	%ymm0, 0(%r15)

	vmulpd	%ymm14, %ymm1, %ymm1
	vmulpd	%ymm15, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1
	vmovupd	%ymm1, 32(%r15)

	vmulpd	%ymm14, %ymm2, %ymm2
	vmulpd	%ymm15, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2
	vmovupd	%ymm2, 64(%r15)

	vmulpd	%ymm14, %ymm3, %ymm3
	vmulpd	%ymm15, %ymm7, %ymm7
	vaddpd	%ymm7, %ymm3, %ymm3
	vmovupd	%ymm3, 96(%r15)

	addq	$16, %r10
	addq	$128, %r15
	jmp	.Lblk16

/*--------------------------------------------------------------------*/
/* Blocks of 4 rows: ymm0 = accP, ymm4 = accQ                         */
/*--------------------------------------------------------------------*/
.Lblk4:
	movq	%rdx, %rax
	subq	%r10, %rax
	cmpq	$4, %rax
	jl	.Lscalar

	movq	%r10, %rax
	shlq	$3, %rax
	leaq	(%r8,%rax), %r12
	leaq	(%rsi,%rax), %r13
	movq	%r9, %r14
	movq	%rdx, %r11

	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm4, %ymm4, %ymm4

	.p2align 4
.Lcol4:
	vbroadcastsd (%r14), %ymm12
	vmulpd	(%r12), %ymm12, %ymm8
	vaddpd	%ymm8, %ymm0, %ymm0
	vmulpd	(%r13), %ymm12, %ymm9
	vaddpd	%ymm9, %ymm4, %ymm4

	addq	%rbx, %r12
	addq	%rbx, %r13
	addq	$8, %r14
	decq	%r11
	jnz	.Lcol4

	vmulpd	%ymm14, %ymm0, %ymm0
	vmulpd	%ymm15, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	vmovupd	%ymm0, (%r15)

	addq	$4, %r10
	addq	$32, %r15
	jmp	.Lblk4

/*--------------------------------------------------------------------*/
/* Scalar remainder rows                                              */
/*--------------------------------------------------------------------*/
.Lscalar:
	cmpq	%rdx, %r10
	jge	.Ldone

	movq	%r10, %rax
	shlq	$3, %rax
	leaq	(%r8,%rax), %r12
	leaq	(%rsi,%rax), %r13
	movq	%r9, %r14
	movq	%rdx, %r11

	vxorpd	%xmm0, %xmm0, %xmm0	/* accP (b2 no longer needed raw) */
	vxorpd	%xmm1, %xmm1, %xmm1	/* accQ */

	.p2align 4
.Lcol1:
	vmovsd	(%r14), %xmm12
	vmulsd	(%r12), %xmm12, %xmm8
	vaddsd	%xmm8, %xmm0, %xmm0
	vmulsd	(%r13), %xmm12, %xmm9
	vaddsd	%xmm9, %xmm1, %xmm1

	addq	%rbx, %r12
	addq	%rbx, %r13
	addq	$8, %r14
	decq	%r11
	jnz	.Lcol1

	vmulsd	%xmm14, %xmm0, %xmm0	/* a1*accP */
	vmulsd	%xmm15, %xmm1, %xmm1	/* b2*accQ */
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r15)

	addq	$1, %r10
	addq	$8, %r15
	jmp	.Lscalar

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	combo_matvec, .-combo_matvec
	.section .note.GNU-stack,"",@progbits
