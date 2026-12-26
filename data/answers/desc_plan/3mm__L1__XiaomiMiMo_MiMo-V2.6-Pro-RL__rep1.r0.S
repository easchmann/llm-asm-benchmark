	.file	"mm3.S"

/*
 * mm3 -- three chained row-major matrix multiplications:
 *
 *	E = A * B     (ni x nk) * (nk x nj)  ->  ni x nj
 *	F = C * D     (nj x nm) * (nm x nl)  ->  nj x nl
 *	G = E * F     (ni x nj) * (nj x nl)  ->  ni x nl
 *
 * x86-64, AT&T syntax, GNU assembler, System V AMD64 ABI, AVX.
 * Leaf function: it calls nothing.
 */

/*
 * GEMM Rreg, Kreg, Mreg -- computes the product of one phase.
 *
 *	%rsi  = left  factor  L : Rreg x Kreg   (row-major)
 *	%r10  = right factor  P : Kreg x Mreg   (row-major)
 *	%rdi  = output        O : Rreg x Mreg   (row-major)
 *
 *	Rreg = number of rows    of O (and of L)      (>= 1)
 *	Kreg = inner dimension   of L / rows  of P    (>= 1)
 *	Mreg = number of columns of O (and of P)      (>= 1)
 *
 * Row stride of L is 8*Kreg bytes, row stride of P and O is 8*Mreg bytes.
 *
 * Clobbers: %rax, %rcx, %rdx, %rsi, %rdi, %r8, %r9, %r11 and the vector
 *           registers %ymm0..%ymm2 (/%xmm0..%xmm2).
 * %r10, Rreg, Kreg and Mreg are only read.  Aligned loads/stores are never
 * used, all memory instructions are unaligned and stay strictly inside the
 * matrices (the 4 / 2 / 1 column tails cover exactly the remaining columns).
 */
	.macro	GEMM Rreg, Kreg, Mreg
	movq	\Rreg, %rdx			/* rows of O still to do */
.Lrow\@:
	movq	%rdi, %r8			/* &O[row][col] */
	movq	%r10, %r9			/* &P[0][col]    */
	movq	\Mreg, %rcx
	shrq	$2, %rcx			/* full 4-column blocks */
	jz	.Ltail2\@

	/* ---- 4 columns at a time (ymm, 4 doubles) ---- */
.Lblk\@:
	vxorpd	%ymm0, %ymm0, %ymm0		/* accumulator */
	xorq	%rax, %rax			/* k = 0 */
	movq	%r9, %r11			/* &P[k][col] */
.Lk4\@:
	vbroadcastsd (%rsi,%rax,8), %ymm2	/* L[row][k] */
	vmovupd	(%r11), %ymm1			/* P[k][col+0 .. col+3] */
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	leaq	(%r11,\Mreg,8), %r11		/* next row of P */
	incq	%rax
	cmpq	\Kreg, %rax
	jne	.Lk4\@
	vmovupd	%ymm0, (%r8)			/* O[row][col .. col+3] */
	addq	$32, %r8
	addq	$32, %r9
	decq	%rcx
	jne	.Lblk\@

	/* ---- remaining columns: 2 wide, then 1 wide ---- */
.Ltail2\@:
	movq	\Mreg, %rcx
	andl	$3, %ecx
	testb	$2, %cl
	jz	.Ltail1\@

	vxorpd	%xmm0, %xmm0, %xmm0
	xorq	%rax, %rax
	movq	%r9, %r11
.Lk2\@:
	vmovddup (%rsi,%rax,8), %xmm2		/* L[row][k] (duplicated) */
	vmovupd	(%r11), %xmm1			/* P[k][col .. col+1] */
	vmulpd	%xmm1, %xmm2, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm0
	leaq	(%r11,\Mreg,8), %r11
	incq	%rax
	cmpq	\Kreg, %rax
	jne	.Lk2\@
	vmovupd	%xmm0, (%r8)
	addq	$16, %r8
	addq	$16, %r9

.Ltail1\@:
	testb	$1, %cl
	jz	.Lnext\@

	vxorpd	%xmm0, %xmm0, %xmm0
	xorq	%rax, %rax
	movq	%r9, %r11
.Lk1\@:
	vmovsd	(%rsi,%rax,8), %xmm2		/* L[row][k] */
	vmulsd	(%r11), %xmm2, %xmm2		/* P[k][col] */
	vaddsd	%xmm2, %xmm0, %xmm0
	leaq	(%r11,\Mreg,8), %r11
	incq	%rax
	cmpq	\Kreg, %rax
	jne	.Lk1\@
	vmovsd	%xmm0, (%r8)

.Lnext\@:
	leaq	(%rsi,\Kreg,8), %rsi		/* next row of L */
	leaq	(%rdi,\Mreg,8), %rdi		/* next row of O */
	decq	%rdx
	jne	.Lrow\@
	.endm

	.text
	.globl	mm3
	.type	mm3, @function
mm3:
	/* frame: after the pushes the incoming stack arguments stay at
	         16(%rbp)=&A 24(%rbp)=&B 32(%rbp)=&F
	         40(%rbp)=&C 48(%rbp)=&D 56(%rbp)=&G
	   -48(%rbp) holds &E for the whole function. */
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$24, %rsp		/* leaves rsp 16-byte aligned */

	movq	%rdi, %r12		/* ni */
	movq	%rsi, %r13		/* nj */
	movq	%rdx, %r14		/* nk */
	movq	%r8,  %r15		/* nm */
	movq	%rcx, %rbx		/* nl */
	movq	%r9,  -48(%rbp)		/* &E */

	/* ---- phase 1 :  E = A * B ------------------------------------ */
	movq	16(%rbp), %rsi		/* &A : ni x nk */
	movq	24(%rbp), %r10		/* &B : nk x nj */
	movq	-48(%rbp), %rdi		/* &E : ni x nj */
	GEMM	%r12, %r14, %r13	/* rows ni,  reduction nk,  columns nj */

	/* ---- phase 2 :  F = C * D ------------------------------------ */
	movq	40(%rbp), %rsi		/* &C : nj x nm */
	movq	48(%rbp), %r10		/* &D : nm x nl */
	movq	32(%rbp), %rdi		/* &F : nj x nl */
	GEMM	%r13, %r15, %rbx	/* rows nj,  reduction nm,  columns nl */

	/* ---- phase 3 :  G = E * F ------------------------------------ */
	movq	-48(%rbp), %rsi		/* &E : ni x nj */
	movq	32(%rbp), %r10		/* &F : nj x nl */
	movq	56(%rbp), %rdi		/* &G : ni x nl */
	GEMM	%r12, %r13, %rbx	/* rows ni,  reduction nj,  columns nl */

	addq	$24, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	mm3, .-mm3

	.section	.note.GNU-stack,"",@progbits
