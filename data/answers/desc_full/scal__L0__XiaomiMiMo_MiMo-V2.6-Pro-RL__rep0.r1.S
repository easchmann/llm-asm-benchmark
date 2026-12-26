/*	scal(long n, double a, double *x)
 *
 * System V AMD64 argument registers (each class is filled independently):
 *	rdi   = n   (long)
 *	xmm0  = a   (double)
 *	rsi   = x   (double *)		<- next free INTEGER register
 *
 * The array is updated in place:  x[i] = a * x[i],  i = 0 .. n-1
 *
 * Strategy:
 *	- broadcast 'a' once into ymm1
 *	- a short scalar prologue (0..3 elements) brings the pointer to a
 *	  32-byte boundary
 *	- an 8-wide AVX loop (2 ymm stores per iteration) handles the bulk
 *	- 4-wide, 2-wide and scalar tails cover the remaining elements
 *	- vzeroupper on exit, so the caller needs no AVX<->SSE transition fixup
 */

	.file	"scal.S"
	.text
	.globl	scal
	.type	scal, @function
	.p2align	4

scal:
	testq	%rdi, %rdi		/* n <= 0: nothing to do (spec says n >= 1) */
	jle	.Lret

	vbroadcastsd	%xmm0, %ymm1	/* ymm1 = [a, a, a, a] */

	/*
	 * Number of doubles needed to reach a 32-byte boundary:
	 *   k = ((-x) & 24) >> 3        -> 0,1,2,3
	 * Clamp it to n, then do k scalar steps.
	 */
	movq	%rsi, %rax
	negq	%rax
	andq	$24, %rax		/* 0, 8, 16, 24 bytes */
	shrq	$3, %rax		/* 0..3 elements */
	cmpq	%rdi, %rax
	cmova	%rdi, %rax		/* never run past the end of x */
	movq	%rax, %rcx
	subq	%rax, %rdi		/* rcx = prologue count, rdi = rest */
	testq	%rcx, %rcx
	jz	.Laligned

	.p2align 4
.Lprologue:
	vmovsd	(%rsi), %xmm0
	vmulsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi)
	addq	$8, %rsi
	decq	%rcx
	jnz	.Lprologue

	/* --- main vector loop: 8 doubles (2 ymm) per iteration --- */
.Laligned:
	cmpq	$8, %rdi
	jb	.Ltail4

	.p2align 4
.Lloop8:
	vmovupd	(%rsi), %ymm0
	vmovupd	32(%rsi), %ymm2
	vmulpd	%ymm1, %ymm0, %ymm0
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm0, (%rsi)
	vmovupd	%ymm2, 32(%rsi)
	addq	$64, %rsi
	subq	$8, %rdi
	cmpq	$8, %rdi
	jae	.Lloop8

	/* --- 4-element remainder (one ymm) --- */
.Ltail4:
	cmpq	$4, %rdi
	jb	.Ltail2
	vmovupd	(%rsi), %ymm0
	vmulpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%rsi)
	addq	$32, %rsi
	subq	$4, %rdi

	/* --- 2-element remainder (one xmm; xmm1[0..1] = [a, a]) --- */
.Ltail2:
	cmpq	$2, %rdi
	jb	.LtailN
	vmovupd	(%rsi), %xmm0
	vmulpd	%xmm1, %xmm0, %xmm0
	vmovupd	%xmm0, (%rsi)
	addq	$16, %rsi
	subq	$2, %rdi

	/* --- scalar remainder --- */
.LtailN:
	testq	%rdi, %rdi
	jz	.Lexit
	.p2align 4
.LtailNloop:
	vmovsd	(%rsi), %xmm0
	vmulsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi)
	addq	$8, %rsi
	decq	%rdi
	jnz	.LtailNloop

.Lexit:
	vzeroupper
.Lret:
	ret

	.size	scal, .-scal
	.section	.note.GNU-stack,"",@progbits
