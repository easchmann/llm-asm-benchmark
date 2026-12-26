/* syrk: C := beta*C + alpha*A*A^T  (lower triangle only, including diagonal)
 *
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A)
 *
 * rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
 *
 * C is n x n row-major, A is n x m row-major.
 *
 * x86-64 System V, GNU as, AT&T syntax.  Uses AVX/AVX2 only (no FMA, no AVX-512).
 */

	.text
	.globl	syrk
	.type	syrk, @function
syrk:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$32, %rsp

	/* keep alpha / beta out of the way */
	vmovapd	%xmm0, %xmm14		/* alpha */
	vmovapd	%xmm1, %xmm15		/* beta  */

	movq	%rsi, %r13
	shlq	$3, %r13		/* r13 = m*8  (A row stride in bytes) */
	movq	%rdi, %r14
	shlq	$3, %r14		/* r14 = n*8  (C row stride in bytes) */

	movq	%rsi, %rax
	andq	$-8, %rax
	movq	%rax, 0(%rsp)		/* m8 = m & ~7 */
	movq	%rsi, %rax
	andq	$-4, %rax
	movq	%rax, 8(%rsp)		/* m4 = m & ~3 */
	movq	%rcx, 16(%rsp)		/* save base of A */

	movq	%rdx, %rbx		/* rbx = &C[i][0] */
	movq	%rcx, %r10		/* r10 = &A[i][0] */
	xorq	%r8, %r8		/* i = 0 */

/* ------------------------------------------------------------------ */
.Lirow:
	cmpq	%rdi, %r8
	jge	.Lend

	xorq	%r9, %r9		/* j = 0 */
	movq	16(%rsp), %rax		/* rax = &A[j][0] */
	movq	%r8, %r11
	incq	%r11			/* nj = i+1 (number of columns to do) */

/* ---------------- block of 4 columns j, j+1, j+2, j+3 ------------- */
.Lj4:
	leaq	4(%r9), %rcx
	cmpq	%r11, %rcx
	ja	.Lj1chk			/* j+4 > nj  -> scalar-column tail */

	leaq	(%rax,%r13), %rdx	/* &A[j+1][0] */
	leaq	(%rdx,%r13), %rbp	/* &A[j+2][0] */
	leaq	(%rbp,%r13), %r15	/* &A[j+3][0] */

	vxorpd	%ymm6, %ymm6, %ymm6
	vxorpd	%ymm7, %ymm7, %ymm7
	vxorpd	%ymm8, %ymm8, %ymm8
	vxorpd	%ymm9, %ymm9, %ymm9
	vxorpd	%ymm10, %ymm10, %ymm10
	vxorpd	%ymm11, %ymm11, %ymm11
	vxorpd	%ymm12, %ymm12, %ymm12
	vxorpd	%ymm13, %ymm13, %ymm13

	xorq	%r12, %r12		/* k = 0 */
	cmpq	$0, 0(%rsp)
	je	.Lb4_4

	.p2align 4
.Lb4_8:
	vmovupd	(%r10,%r12,8), %ymm4
	vmovupd	32(%r10,%r12,8), %ymm5

	vmulpd	(%rax,%r12,8), %ymm4, %ymm2
	vaddpd	%ymm2, %ymm6, %ymm6
	vmulpd	32(%rax,%r12,8), %ymm5, %ymm3
	vaddpd	%ymm3, %ymm7, %ymm7

	vmulpd	(%rdx,%r12,8), %ymm4, %ymm2
	vaddpd	%ymm2, %ymm8, %ymm8
	vmulpd	32(%rdx,%r12,8), %ymm5, %ymm3
	vaddpd	%ymm3, %ymm9, %ymm9

	vmulpd	(%rbp,%r12,8), %ymm4, %ymm2
	vaddpd	%ymm2, %ymm10, %ymm10
	vmulpd	32(%rbp,%r12,8), %ymm5, %ymm3
	vaddpd	%ymm3, %ymm11, %ymm11

	vmulpd	(%r15,%r12,8), %ymm4, %ymm2
	vaddpd	%ymm2, %ymm12, %ymm12
	vmulpd	32(%r15,%r12,8), %ymm5, %ymm3
	vaddpd	%ymm3, %ymm13, %ymm13

	addq	$8, %r12
	cmpq	0(%rsp), %r12
	jb	.Lb4_8

.Lb4_4:
	vaddpd	%ymm7, %ymm6, %ymm6
	vaddpd	%ymm9, %ymm8, %ymm8
	vaddpd	%ymm11, %ymm10, %ymm10
	vaddpd	%ymm13, %ymm12, %ymm12

	cmpq	8(%rsp), %r12
	jae	.Lb4_h

	.p2align 4
.Lb4_4l:
	vmovupd	(%r10,%r12,8), %ymm4
	vmulpd	(%rax,%r12,8), %ymm4, %ymm2
	vaddpd	%ymm2, %ymm6, %ymm6
	vmulpd	(%rdx,%r12,8), %ymm4, %ymm2
	vaddpd	%ymm2, %ymm8, %ymm8
	vmulpd	(%rbp,%r12,8), %ymm4, %ymm2
	vaddpd	%ymm2, %ymm10, %ymm10
	vmulpd	(%r15,%r12,8), %ymm4, %ymm2
	vaddpd	%ymm2, %ymm12, %ymm12
	addq	$4, %r12
	cmpq	8(%rsp), %r12
	jb	.Lb4_4l

.Lb4_h:
	/* horizontal reductions */
	vextractf128 $1, %ymm6, %xmm2
	vaddpd	%xmm2, %xmm6, %xmm6
	vunpckhpd %xmm6, %xmm6, %xmm2
	vaddsd	%xmm2, %xmm6, %xmm6

	vextractf128 $1, %ymm8, %xmm2
	vaddpd	%xmm2, %xmm8, %xmm8
	vunpckhpd %xmm8, %xmm8, %xmm2
	vaddsd	%xmm2, %xmm8, %xmm8

	vextractf128 $1, %ymm10, %xmm2
	vaddpd	%xmm2, %xmm10, %xmm10
	vunpckhpd %xmm10, %xmm10, %xmm2
	vaddsd	%xmm2, %xmm10, %xmm10

	vextractf128 $1, %ymm12, %xmm2
	vaddpd	%xmm2, %xmm12, %xmm12
	vunpckhpd %xmm12, %xmm12, %xmm2
	vaddsd	%xmm2, %xmm12, %xmm12

	cmpq	%rsi, %r12
	jae	.Lb4_st

	.p2align 4
.Lb4_1l:
	vmovsd	(%r10,%r12,8), %xmm4
	vmulsd	(%rax,%r12,8), %xmm4, %xmm2
	vaddsd	%xmm2, %xmm6, %xmm6
	vmulsd	(%rdx,%r12,8), %xmm4, %xmm2
	vaddsd	%xmm2, %xmm8, %xmm8
	vmulsd	(%rbp,%r12,8), %xmm4, %xmm2
	vaddsd	%xmm2, %xmm10, %xmm10
	vmulsd	(%r15,%r12,8), %xmm4, %xmm2
	vaddsd	%xmm2, %xmm12, %xmm12
	incq	%r12
	cmpq	%rsi, %r12
	jb	.Lb4_1l

.Lb4_st:
	vmovsd	(%rbx,%r9,8), %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2
	vmulsd	%xmm14, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm2, %xmm2
	vmovsd	%xmm2, (%rbx,%r9,8)

	vmovsd	8(%rbx,%r9,8), %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2
	vmulsd	%xmm14, %xmm8, %xmm8
	vaddsd	%xmm8, %xmm2, %xmm2
	vmovsd	%xmm2, 8(%rbx,%r9,8)

	vmovsd	16(%rbx,%r9,8), %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2
	vmulsd	%xmm14, %xmm10, %xmm10
	vaddsd	%xmm10, %xmm2, %xmm2
	vmovsd	%xmm2, 16(%rbx,%r9,8)

	vmovsd	24(%rbx,%r9,8), %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2
	vmulsd	%xmm14, %xmm12, %xmm12
	vaddsd	%xmm12, %xmm2, %xmm2
	vmovsd	%xmm2, 24(%rbx,%r9,8)

	addq	$4, %r9
	leaq	(%r15,%r13), %rax	/* next &A[j][0] */
	jmp	.Lj4

/* ---------------- remaining single columns ------------------------ */
.Lj1chk:
	cmpq	%r11, %r9
	jae	.Ljdone

	vxorpd	%ymm6, %ymm6, %ymm6
	vxorpd	%ymm7, %ymm7, %ymm7
	xorq	%r12, %r12
	cmpq	$0, 0(%rsp)
	je	.Lj1_4

	.p2align 4
.Lj1_8:
	vmovupd	(%r10,%r12,8), %ymm4
	vmovupd	32(%r10,%r12,8), %ymm5
	vmulpd	(%rax,%r12,8), %ymm4, %ymm2
	vmulpd	32(%rax,%r12,8), %ymm5, %ymm3
	vaddpd	%ymm2, %ymm6, %ymm6
	vaddpd	%ymm3, %ymm7, %ymm7
	addq	$8, %r12
	cmpq	0(%rsp), %r12
	jb	.Lj1_8

.Lj1_4:
	vaddpd	%ymm7, %ymm6, %ymm6
	cmpq	8(%rsp), %r12
	jae	.Lj1_h

	.p2align 4
.Lj1_4l:
	vmovupd	(%r10,%r12,8), %ymm4
	vmulpd	(%rax,%r12,8), %ymm4, %ymm2
	vaddpd	%ymm2, %ymm6, %ymm6
	addq	$4, %r12
	cmpq	8(%rsp), %r12
	jb	.Lj1_4l

.Lj1_h:
	vextractf128 $1, %ymm6, %xmm2
	vaddpd	%xmm2, %xmm6, %xmm6
	vunpckhpd %xmm6, %xmm6, %xmm2
	vaddsd	%xmm2, %xmm6, %xmm6

	cmpq	%rsi, %r12
	jae	.Lj1_st

	.p2align 4
.Lj1_1l:
	vmovsd	(%r10,%r12,8), %xmm4
	vmulsd	(%rax,%r12,8), %xmm4, %xmm2
	vaddsd	%xmm2, %xmm6, %xmm6
	incq	%r12
	cmpq	%rsi, %r12
	jb	.Lj1_1l

.Lj1_st:
	vmovsd	(%rbx,%r9,8), %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2
	vmulsd	%xmm14, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm2, %xmm2
	vmovsd	%xmm2, (%rbx,%r9,8)

	incq	%r9
	addq	%r13, %rax
	jmp	.Lj1chk

/* ------------------------------------------------------------------ */
.Ljdone:
	incq	%r8
	addq	%r13, %r10		/* next A row */
	addq	%r14, %rbx		/* next C row */
	jmp	.Lirow

.Lend:
	vzeroupper
	addq	$32, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	syrk, .-syrk
	.section	.note.GNU-stack,"",@progbits
