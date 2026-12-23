/*
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * (i,j,k) element of an n x n x n array is at (i*n + j)*n + k  (k fastest).
 *
 * Half step (src -> dst) over the interior:
 *    dst[i][j][k] = src[i][j][k]
 *                 + 0.125*(src[i+1][j][k] - 2*src[i][j][k] + src[i-1][j][k])
 *                 + 0.125*(src[i][j+1][k] - 2*src[i][j][k] + src[i][j-1][k])
 *                 + 0.125*(src[i][j][k+1] - 2*src[i][j][k] + src[i][j][k-1])
 * The k direction is contiguous, so it is processed with 4-wide AVX vectors
 * (plus a scalar tail); the arithmetic is performed in exactly the evaluation
 * order of the source expression.
 */

	.text
	.globl	heat3d
	.type	heat3d, @function
heat3d:
	/* rdi = tsteps, rsi = n, rdx = A, rcx = B */
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	leaq	-2(%rsi), %r10		/* r10 = n-2 : interior cells per row    */
	leaq	(,%rsi,8), %r13		/* r13 = 8*n : row stride                */
	imulq	%r13, %rsi		/* rsi = 8*n*n                           */
	movq	%rsi, %r14		/* r14 = 8*n*n : plane stride            */
	leaq	(%rdi,%rdi), %r15	/* r15 = 2*tsteps half steps             */
	leaq	8(%rdx,%r13), %rbx
	addq	%r14, %rbx		/* rbx = &A[1][1][1] of current src      */
	movq	%rcx, %r12
	subq	%rdx, %r12		/* r12 = B - A : dst address = src + r12 */

	vbroadcastsd	.Lc125(%rip), %ymm8	/* 0.125 in every lane */

	testq	%r15, %r15
	je	.Ldone

.Lhalf:				/* one half step over the interior */
	movq	%rbx, %rdi		/* rdi = &src[1][1][1] */
	movq	%r10, %r11		/* i counter = n-2 planes */
.Li:
	movq	%r10, %rax		/* j counter = n-2 rows */
.Lj:
	movq	%rdi, %rsi
	subq	%r13, %rsi		/* &src[i][j-1][1] */
	movq	%rdi, %r8
	addq	%r13, %r8		/* &src[i][j+1][1] */
	movq	%rdi, %r9
	subq	%r14, %r9		/* &src[i-1][j][1] */
	movq	%rdi, %rcx
	addq	%r14, %rcx		/* &src[i+1][j][1] */

	movq	%r10, %rbp		/* remaining cells in the row = n-2 */
	movq	%rbp, %rdx
	shrq	$2, %rdx		/* number of 4-wide chunks */
	testq	%rdx, %rdx
	je	.Lvecdone

	/* ---- 4 doubles at a time ------------------------------------- */
.Lvec:
	vmovupd	(%rdi), %ymm0		/* c     = src[i][j][k..k+3] */
	vmovupd	(%rsi), %ymm3		/* j-1                        */
	vmovupd	(%r8), %ymm4		/* j+1                        */
	vmovupd	(%r9), %ymm1		/* i-1                        */
	vmovupd	(%rcx), %ymm2		/* i+1                        */
	vmovupd	-8(%rdi), %ymm5		/* k-1                        */
	vmovupd	8(%rdi), %ymm6		/* k+1                        */

	vaddpd	%ymm0, %ymm0, %ymm9	/* 2*c                        */
	vsubpd	%ymm9, %ymm2, %ymm7	/* (i+1) - 2c                 */
	vsubpd	%ymm9, %ymm4, %ymm10	/* (j+1) - 2c                 */
	vsubpd	%ymm9, %ymm6, %ymm11	/* (k+1) - 2c                 */
	vaddpd	%ymm7, %ymm1, %ymm7	/* ... + (i-1)                */
	vaddpd	%ymm10, %ymm3, %ymm10	/* ... + (j-1)                */
	vaddpd	%ymm11, %ymm5, %ymm11	/* ... + (k-1)                */
	vmulpd	%ymm8, %ymm7, %ymm7	/* 0.125 * X                  */
	vmulpd	%ymm8, %ymm10, %ymm10	/* 0.125 * Y                  */
	vmulpd	%ymm8, %ymm11, %ymm11	/* 0.125 * Z                  */
	vaddpd	%ymm7, %ymm0, %ymm0	/* c + 0.125*X                */
	vaddpd	%ymm10, %ymm0, %ymm0	/* + 0.125*Y                  */
	vaddpd	%ymm11, %ymm0, %ymm0	/* + 0.125*Z                  */
	vmovupd	%ymm0, (%rdi,%r12)	/* store to dst               */

	addq	$32, %rdi
	addq	$32, %rsi
	addq	$32, %r8
	addq	$32, %r9
	addq	$32, %rcx
	decq	%rdx
	jne	.Lvec

.Lvecdone:
	andq	$3, %rbp		/* tail elements (n-2) mod 4 */
	je	.Lrowdone

	/* ---- scalar tail --------------------------------------------- */
.Lscal:
	vmovsd	(%rdi), %xmm0
	vmovsd	(%rsi), %xmm3
	vmovsd	(%r8), %xmm4
	vmovsd	(%r9), %xmm1
	vmovsd	(%rcx), %xmm2
	vmovsd	-8(%rdi), %xmm5
	vmovsd	8(%rdi), %xmm6

	vaddsd	%xmm0, %xmm0, %xmm9
	vsubsd	%xmm9, %xmm2, %xmm7
	vsubsd	%xmm9, %xmm4, %xmm10
	vsubsd	%xmm9, %xmm6, %xmm11
	vaddsd	%xmm7, %xmm1, %xmm7
	vaddsd	%xmm10, %xmm3, %xmm10
	vaddsd	%xmm11, %xmm5, %xmm11
	vmulsd	%xmm8, %xmm7, %xmm7
	vmulsd	%xmm8, %xmm10, %xmm10
	vmulsd	%xmm8, %xmm11, %xmm11
	vaddsd	%xmm7, %xmm0, %xmm0
	vaddsd	%xmm10, %xmm0, %xmm0
	vaddsd	%xmm11, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdi,%r12)

	addq	$8, %rdi
	addq	$8, %rsi
	addq	$8, %r8
	addq	$8, %r9
	addq	$8, %rcx
	decq	%rbp
	jne	.Lscal

.Lrowdone:
	/* rdi points at &src[i][j][n-1]; &src[i][j+1][1] is 16 bytes later */
	addq	$16, %rdi
	decq	%rax
	jne	.Lj

	/* next plane: &src[i+1][1][1] = &src[i][n-1][n-1]'s row + 2 rows */
	leaq	(%rdi,%r13,2), %rdi
	decq	%r11
	jne	.Li

	/* next half step: the destination becomes the source */
	addq	%r12, %rbx
	negq	%r12
	decq	%r15
	jne	.Lhalf

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	heat3d, .-heat3d

	.section	.rodata
	.p2align	3
.Lc125:
	.quad	0x3fc0000000000000	/* 0.125 */
