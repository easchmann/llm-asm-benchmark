/* syrk: C := beta*C + alpha*A*A^T  (lower triangle only)
 *
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A)
 *
 *   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta,
 *   rdx = C (n x n, row-major), rcx = A (n x m, row-major)
 *
 * for i in [0,n):
 *   for j in [0,i]:
 *     C[i*n+j] = beta*C[i*n+j] + alpha * sum_k A[i*m+k]*A[j*m+k]
 */

	.text
	.globl	syrk
	.type	syrk, @function
syrk:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	testq	%rdi, %rdi		/* n <= 0 ? */
	jle	.Ldone
	testq	%rsi, %rsi		/* m <= 0 ? */
	jle	.Ldone

	vmovapd	%xmm0, %xmm14		/* xmm14 = alpha */
	vmovapd	%xmm1, %xmm15		/* xmm15 = beta  */

	movq	%rsi, %r11
	shlq	$3, %r11		/* r11 = m*8  (A row stride in bytes) */

	movq	%rdx, %r15		/* r15 = pCrow = C + i*n*8 */
	movq	%rcx, %r12		/* r12 = pAi   = A + i*m*8 */

	movq	%rdi, %rdx
	shlq	$3, %rdx		/* rdx = n*8  (C row stride in bytes) */

	xorq	%r8, %r8		/* i = 0 */

/* ---------------- loop over rows i ---------------- */
.Lrow:
	movq	%r15, %r14		/* r14 = &C[i][0] */
	movq	%rcx, %r13		/* r13 = pAj = A + j*m*8, j = 0 */
	xorq	%r9, %r9		/* j = 0 */

/* ---------------- loop over columns j = 0..i ---------------- */
.Lcol:
	movq	%r12, %rax		/* rax -> A[i][k] */
	movq	%r13, %rbx		/* rbx -> A[j][k] */
	movq	%rsi, %r10		/* k remaining = m */

	vxorpd	%xmm2, %xmm2, %xmm2	/* accumulators */
	vxorpd	%xmm3, %xmm3, %xmm3

	cmpq	$8, %r10
	jb	.Ltail4

	/* 8 doubles per iteration */
.Lloop8:
	vmovupd	(%rax), %ymm4
	vmovupd	32(%rax), %ymm5
	vmovupd	(%rbx), %ymm6
	vmovupd	32(%rbx), %ymm7
	vmulpd	%ymm6, %ymm4, %ymm4
	vmulpd	%ymm7, %ymm5, %ymm5
	vaddpd	%ymm4, %ymm2, %ymm2
	vaddpd	%ymm5, %ymm3, %ymm3
	addq	$64, %rax
	addq	$64, %rbx
	subq	$8, %r10
	cmpq	$8, %r10
	jae	.Lloop8

.Ltail4:
	vaddpd	%ymm3, %ymm2, %ymm2
	cmpq	$4, %r10
	jb	.Lhsum
	vmovupd	(%rax), %ymm4
	vmovupd	(%rbx), %ymm6
	vmulpd	%ymm6, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	addq	$32, %rax
	addq	$32, %rbx
	subq	$4, %r10

.Lhsum:
	/* horizontal sum of ymm2 -> xmm2 (scalar, low lane) */
	vextractf128 $1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vunpckhpd %xmm2, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

	testq	%r10, %r10
	jz	.Ldotdone

	/* scalar remainder (0..3 elements) */
.Lscal:
	vmovsd	(%rax), %xmm4
	vmulsd	(%rbx), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2
	addq	$8, %rax
	addq	$8, %rbx
	decq	%r10
	jnz	.Lscal

.Ldotdone:
	vmulsd	%xmm14, %xmm2, %xmm2	/* alpha * dot */
	vmovsd	(%r14), %xmm5
	vmulsd	%xmm15, %xmm5, %xmm5	/* beta * C[i][j] */
	vaddsd	%xmm5, %xmm2, %xmm2
	vmovsd	%xmm2, (%r14)

	addq	$8, %r14		/* next column of C */
	addq	%r11, %r13		/* next row of A (j+1) */
	incq	%r9
	cmpq	%r8, %r9
	jle	.Lcol			/* while j <= i */

	addq	%r11, %r12		/* next row of A (i+1) */
	addq	%rdx, %r15		/* next row of C */
	incq	%r8
	cmpq	%rdi, %r8
	jl	.Lrow

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	syrk, .-syrk
	.section	.note.GNU-stack,"",@progbits
