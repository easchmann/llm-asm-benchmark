	.file	"gesummv.S"

/*
 *  void gesummv(long n, double alpha, double beta,
 *               const double *A, const double *B, double *tmp,
 *               const double *x, double *y)
 *
 *  Computes  y = alpha * A * x + beta * B * x
 *
 *  A, B : n x n, row-major (element (i,j) at index i*n + j)
 *  tmp, x, y : vectors of length n  (tmp is scratch, y is write-only)
 *
 *  SysV AMD64 ABI:  n in %rdi, alpha in %xmm0, beta in %xmm1,
 *                   A in %rsi, B in %rdx, tmp in %rcx, x in %r8, y in %r9
 */

	.text
	.globl	gesummv
	.type	gesummv, @function
	.p2align 4
gesummv:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15		/* 5 pushes: %rsp stays 16-byte aligned */
				/* (no calls, no stack memory used)     */

	movq	%rsi, %rbx	/* rbx = current row of A            */
	movq	%rdx, %r12	/* r12 = current row of B            */
	movq	%rcx, %r14	/* r14 = &tmp[i]                     */
	movq	%r8,  %r13	/* r13 = x (base)                    */
	movq	%r9,  %r15	/* r15 = &y[i]                       */
	vmovapd	%xmm0, %xmm14	/* alpha                             */
	vmovapd	%xmm1, %xmm15	/* beta                              */

	movq	%rdi, %rsi	/* outer counter: rows remaining     */

	.p2align 4
.Lrow:
	movq	%rbx, %r8	/* cursor in current A row           */
	movq	%r12, %r9	/* cursor in current B row           */
	movq	%r13, %rdx	/* cursor in x                       */

	vxorpd	%ymm0, %ymm0, %ymm0	/* accA0 */
	vxorpd	%ymm1, %ymm1, %ymm1	/* accA1 */
	vxorpd	%ymm2, %ymm2, %ymm2	/* accB0 */
	vxorpd	%ymm3, %ymm3, %ymm3	/* accB1 */

	movq	%rdi, %rax
	shrq	$3, %rax		/* K = n / 8 (= n >> 3) */
	testq	%rax, %rax
	jz	.Lreduce

	.p2align 4
.Lvec:					/* 8 columns per iteration */
	vmovupd	(%r8), %ymm4		/* A[i][j .. j+3]   */
	vmovupd	32(%r8), %ymm5		/* A[i][j+4 .. j+7] */
	vmovupd	(%r9), %ymm6		/* B[i][j .. j+3]   */
	vmovupd	32(%r9), %ymm7		/* B[i][j+4 .. j+7] */
	vmovupd	(%rdx), %ymm8		/* x[j .. j+3]      */
	vmovupd	32(%rdx), %ymm9		/* x[j+4 .. j+7]    */

	vmulpd	%ymm8, %ymm4, %ymm10
	vaddpd	%ymm10, %ymm0, %ymm0
	vmulpd	%ymm9, %ymm5, %ymm11
	vaddpd	%ymm11, %ymm1, %ymm1
	vmulpd	%ymm8, %ymm6, %ymm10
	vaddpd	%ymm10, %ymm2, %ymm2
	vmulpd	%ymm9, %ymm7, %ymm11
	vaddpd	%ymm11, %ymm3, %ymm3

	addq	$64, %r8
	addq	$64, %r9
	addq	$64, %rdx
	decq	%rax
	jnz	.Lvec

.Lreduce:				/* horizontal reduction, A part */
	vaddpd	%ymm1, %ymm0, %ymm10
	vextractf128	$1, %ymm10, %xmm11
	vaddpd	%xmm11, %xmm10, %xmm10
	vpermilpd	$1, %xmm10, %xmm11
	vaddsd	%xmm11, %xmm10, %xmm12	/* xmm12 = dotA (vector part) */

					/* horizontal reduction, B part */
	vaddpd	%ymm3, %ymm2, %ymm10
	vextractf128	$1, %ymm10, %xmm11
	vaddpd	%xmm11, %xmm10, %xmm10
	vpermilpd	$1, %xmm10, %xmm11
	vaddsd	%xmm11, %xmm10, %xmm13	/* xmm13 = dotB (vector part) */

	movq	%rdi, %rcx
	andq	$7, %rcx		/* R = n mod 8 */
	testq	%rcx, %rcx
	jz	.Lrowdone

.Lscal:					/* scalar tail columns */
	vmovsd	(%rdx), %xmm5		/* x[j]      */
	vmovsd	(%r8), %xmm4		/* A[i][j]   */
	vmulsd	%xmm5, %xmm4, %xmm6
	vaddsd	%xmm6, %xmm12, %xmm12
	vmovsd	(%r9), %xmm4		/* B[i][j]   */
	vmulsd	%xmm5, %xmm4, %xmm6
	vaddsd	%xmm6, %xmm13, %xmm13
	addq	$8, %r8
	addq	$8, %r9
	addq	$8, %rdx
	decq	%rcx
	jnz	.Lscal

.Lrowdone:
	vmovsd	%xmm12, (%r14)		/* tmp[i] = (A x)[i]         */
	vmulsd	%xmm14, %xmm12, %xmm4	/* alpha * tmp[i]            */
	vmulsd	%xmm15, %xmm13, %xmm5	/* beta * (B x)[i]           */
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r15)		/* y[i] = alpha*dotA + beta*dotB */

	addq	$8, %r14		/* next tmp element */
	addq	$8, %r15		/* next y element   */
	leaq	(%rbx,%rdi,8), %rbx	/* next A row (+8*n bytes) */
	leaq	(%r12,%rdi,8), %r12	/* next B row (+8*n bytes) */
	decq	%rsi
	jnz	.Lrow

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	gesummv, .-gesummv
	.section	.note.GNU-stack,"",@progbits
