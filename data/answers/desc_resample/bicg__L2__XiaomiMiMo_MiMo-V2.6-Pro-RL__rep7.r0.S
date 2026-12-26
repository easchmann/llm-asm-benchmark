	.file	"bicg.S"

	.text
	.p2align 4,,15
	.globl	bicg
	.type	bicg, @function
bicg:
	/*
	 * System V AMD64:
	 *   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
	 *
	 * s = A^T * r,  q = A * p   (A is n x m, row major)
	 *
	 * Single streaming pass over A: for every row i
	 *   q[i] = sum_j A[i,j]*p[j]
	 *   s[j] += A[i,j]*r[i]      for all j
	 * so A is read exactly once and s is read/written once per row.
	 */
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbx		/* rbx = m                      */
	movq	%rdx, %r12		/* r12 = A  (current row ptr)   */
	movq	%rcx, %r13		/* r13 = s  (base)              */
	movq	%r9,  %r14		/* r14 = p  (base)              */
	movq	%r8,  %rbp		/* rbp = &q[i] (current)        */
	movq	56(%rsp), %r15		/* r15 = &r[i] (current)        */
					/* rsi = n  (row counter)       */

	/* ---------------- zero s[0 .. m-1] ---------------- */
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%rbx, %rdx
	movq	%r13, %rax
	cmpq	$8, %rdx
	jb	.Lzero_tail
.Lzero_loop8:
	vmovupd	%ymm0, (%rax)
	vmovupd	%ymm0, 32(%rax)
	addq	$64, %rax
	subq	$8, %rdx
	cmpq	$8, %rdx
	jae	.Lzero_loop8
.Lzero_tail:
	cmpq	$4, %rdx
	jb	.Lzero_scalar
	vmovupd	%ymm0, (%rax)
	addq	$32, %rax
	subq	$4, %rdx
.Lzero_scalar:
	testq	%rdx, %rdx
	jz	.Lzero_done
.Lzero_scalar_loop:
	movq	$0, (%rax)
	addq	$8, %rax
	decq	%rdx
	jnz	.Lzero_scalar_loop
.Lzero_done:

	testq	%rsi, %rsi
	jz	.Ldone

	/* ---------------- loop over rows ---------------- */
.Lrow_loop:
	vbroadcastsd	(%r15), %ymm0		/* ymm0 = r[i] broadcast (x4) */

	movq	%r12, %rax			/* A row pointer              */
	movq	%r14, %rdi			/* p pointer                  */
	movq	%r13, %rcx			/* s pointer                  */
	movq	%rbx, %rdx			/* j counter = m              */

	vxorpd	%ymm1, %ymm1, %ymm1		/* q accumulators             */
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%xmm8, %xmm8, %xmm8		/* scalar q accumulator       */

	cmpq	$8, %rdx
	jb	.Ltail4

	/* 8 elements per iteration, two accumulators */
.Lloop8:
	vmovupd	(%rax), %ymm3
	vmovupd	(%rdi), %ymm4
	vmovupd	(%rcx), %ymm5
	vmulpd	%ymm3, %ymm4, %ymm4		/* a * p                      */
	vaddpd	%ymm4, %ymm1, %ymm1
	vmulpd	%ymm3, %ymm0, %ymm3		/* a * r[i]                   */
	vaddpd	%ymm3, %ymm5, %ymm5
	vmovupd	%ymm5, (%rcx)			/* s[j..j+3] updated          */

	vmovupd	32(%rax), %ymm3
	vmovupd	32(%rdi), %ymm4
	vmovupd	32(%rcx), %ymm5
	vmulpd	%ymm3, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	vmulpd	%ymm3, %ymm0, %ymm3
	vaddpd	%ymm3, %ymm5, %ymm5
	vmovupd	%ymm5, 32(%rcx)

	addq	$64, %rax
	addq	$64, %rdi
	addq	$64, %rcx
	subq	$8, %rdx
	cmpq	$8, %rdx
	jae	.Lloop8

	/* optional block of 4 */
.Ltail4:
	cmpq	$4, %rdx
	jb	.Ltail_scalar
	vmovupd	(%rax), %ymm3
	vmovupd	(%rdi), %ymm4
	vmovupd	(%rcx), %ymm5
	vmulpd	%ymm3, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1
	vmulpd	%ymm3, %ymm0, %ymm3
	vaddpd	%ymm3, %ymm5, %ymm5
	vmovupd	%ymm5, (%rcx)
	addq	$32, %rax
	addq	$32, %rdi
	addq	$32, %rcx
	subq	$4, %rdx

	/* remaining scalar elements (0 .. 3) */
.Ltail_scalar:
	testq	%rdx, %rdx
	jz	.Lrow_store
.Lscalar_loop:
	vmovsd	(%rax), %xmm3
	vmovsd	(%rdi), %xmm4
	vmovsd	(%rcx), %xmm5
	vmulsd	%xmm3, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm8, %xmm8
	vmulsd	%xmm3, %xmm0, %xmm3
	vaddsd	%xmm3, %xmm5, %xmm5
	vmovsd	%xmm5, (%rcx)
	addq	$8, %rax
	addq	$8, %rdi
	addq	$8, %rcx
	decq	%rdx
	jnz	.Lscalar_loop

	/* horizontal reduction of the q accumulators -> q[i] */
.Lrow_store:
	vaddpd	%ymm2, %ymm1, %ymm1		/* 4 partial sums             */
	vextractf128	$1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1		/* [a0+a2, a1+a3]             */
	vunpckhpd %xmm1, %xmm1, %xmm2		/* a1+a3                      */
	vaddsd	%xmm2, %xmm1, %xmm1		/* sum of vector part         */
	vaddsd	%xmm8, %xmm1, %xmm1		/* + scalar tail              */
	vmovsd	%xmm1, (%rbp)

	leaq	(%r12,%rbx,8), %r12		/* next row of A              */
	addq	$8, %r15
	addq	$8, %rbp
	decq	%rsi
	jnz	.Lrow_loop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
