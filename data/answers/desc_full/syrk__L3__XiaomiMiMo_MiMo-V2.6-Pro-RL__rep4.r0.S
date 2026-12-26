/*
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A);
 *
 *   C : n x n matrix, row major
 *   A : n x m matrix, row major
 *
 * For 0 <= j <= i < n:
 *     C[i][j] = alpha * sum_{k=0}^{m-1} A[i][k] * A[j][k] + beta * C[i][j]
 * Entries with j > i are left untouched.
 *
 * Calling convention (System V AMD64):
 *   %rdi = n, %rsi = m, %xmm0 = alpha, %xmm1 = beta, %rdx = C, %rcx = A
 *
 * Uses AVX (no AVX-512), calls nothing.
 *
 * Register map after the prologue
 *   %rdi  = n                       %rsi  = m
 *   %xmm0 = alpha (kept here)       %xmm1 = beta (kept here)
 *   %rdx  = &A[0][0] (base of A)    %rbx  = A row stride = 8*m
 *   %rbp  = C row stride = 8*n      %r8   = i
 *   %r9   = &A[i][0]                %r10  = &C[i][0]
 *   %r14  = &A[j][0]                %r15  = &C[i][j]
 *   %rax  = pending inner iterations, %r11 = k (dot product index)
 *   %rcx  = scratch
 */

	.text
	.globl	syrk
	.type	syrk, @function
	.p2align	4
syrk:
	pushq	%rbx
	pushq	%rbp
	pushq	%r14
	pushq	%r15
	subq	$8, %rsp		/* stack stays 16 byte aligned */

	leaq	(,%rsi,8), %rbx		/* A row stride   */
	leaq	(,%rdi,8), %rbp		/* C row stride   */

	movq	%rdx, %r10		/* &C[0][0]       */
	movq	%rcx, %r9		/* &A[0][0]       */
	movq	%rcx, %rdx		/* keep A base    */
	xorl	%r8d, %r8d		/* i = 0          */

	.p2align	4
.Li:
	movq	%rdx, %r14		/* &A[0][0] : start of row j */
	movq	%r10, %r15		/* &C[i][0] : current C element */
	leaq	1(%r8), %rax		/* j runs over 0 .. i  */

	.p2align	4
.Lj:
	/*
	 * dot = sum_{k<m} A[i][k] * A[j][k]
	 *   %ymm2 = accumulator for k = k0..k0+3 (+ the 4-wide tail)
	 *   %ymm3 = accumulator for k = k0+4..k0+7
	 *   %xmm8 = scalar tail accumulator
	 */
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	xorq	%r11, %r11		/* k = 0                */
	movq	%rsi, %rcx
	shrq	$3, %rcx		/* number of 8-wide groups */
	testq	%rcx, %rcx
	jz	.Lrem

	.p2align	4
.Ldot8:
	vmovupd	(%r9,%r11,8), %ymm4
	vmovupd	(%r14,%r11,8), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	vmovupd	32(%r9,%r11,8), %ymm6
	vmovupd	32(%r14,%r11,8), %ymm7
	vmulpd	%ymm7, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm3, %ymm3
	addq	$8, %r11
	decq	%rcx
	jnz	.Ldot8

.Lrem:
	/* at most 4 doubles may be handled as a 4-wide group */
	leaq	4(%r11), %rcx
	cmpq	%rsi, %rcx
	ja	.Lscalar
	vmovupd	(%r9,%r11,8), %ymm4
	vmovupd	(%r14,%r11,8), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	movq	%rcx, %r11

.Lscalar:
	vxorpd	%xmm8, %xmm8, %xmm8
	.p2align	4
.Lscalar_loop:
	cmpq	%rsi, %r11
	jae	.Lreduce
	vmovsd	(%r9,%r11,8), %xmm4
	vmovsd	(%r14,%r11,8), %xmm5
	vmulsd	%xmm5, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm8, %xmm8
	incq	%r11
	jmp	.Lscalar_loop

.Lreduce:
	/* horizontal reduction of %ymm2, %ymm3 and the scalar tail */
	vaddpd	%ymm3, %ymm2, %ymm2
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2		/* [s0, s1]              */
	vaddsd	%xmm8, %xmm2, %xmm2		/* [s0+t, s1]            */
	vhaddpd	%xmm2, %xmm2, %xmm2		/* dot in low 64 bits    */

	/* C[i][j] = alpha * dot + beta * C[i][j] */
	vmulsd	%xmm0, %xmm2, %xmm2		/* alpha * dot           */
	vmovsd	(%r15), %xmm6
	vmulsd	%xmm1, %xmm6, %xmm6		/* beta  * C[i][j]       */
	vaddsd	%xmm6, %xmm2, %xmm2
	vmovsd	%xmm2, (%r15)

	addq	%rbx, %r14			/* next A row (j+1)      */
	addq	$8, %r15			/* next C element        */
	decq	%rax
	jnz	.Lj

	addq	%rbx, %r9			/* A[i]  -> A[i+1]       */
	addq	%rbp, %r10			/* C[i]  -> C[i+1]       */
	incq	%r8
	cmpq	%rdi, %r8
	jb	.Li

	vzeroupper
	addq	$8, %rsp
	popq	%r15
	popq	%r14
	popq	%rbp
	popq	%rbx
	ret
	.size	syrk, .-syrk

	.section	.note.GNU-stack,"",@progbits
