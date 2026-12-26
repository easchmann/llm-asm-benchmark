/*
 * nrm2 - Euclidean norm of a vector of doubles.
 *
 *   double nrm2(long n, const double *x)
 *
 * System V AMD64 ABI:  n -> %rdi,  x -> %rsi,  result -> %xmm0
 *
 * Computes  s = sum_{i=0}^{n-1} x[i]*x[i]   and returns sqrt(s).
 *
 * GNU assembler, AT&T syntax.  Uses only SSE2/AVX/AVX2 (no FMA, no AVX-512),
 * and calls no other function (the square root is done with the v*sqrt*sd
 * instruction).
 */

	.file	"nrm2.S"
	.text
	.globl	nrm2
	.p2align	4, 0x90
	.type	nrm2, @function

nrm2:
	/* ymm0, ymm1: two independent vector accumulators (4 doubles each) */
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1

	movq	%rdi, %rcx		/* rcx = number of elements left */

	/* ---- 8 doubles per iteration, 2 YMM accumulators ---------------- */
.Lloop8:
	cmpq	$8, %rcx
	jb	.Lloop4

	vmovupd	(%rsi), %ymm2		/* x[i .. i+3] (unaligned load) */
	vmovupd	32(%rsi), %ymm3		/* x[i+4 .. i+7] */
	addq	$64, %rsi
	subq	$8, %rcx

	vmulpd	%ymm2, %ymm2, %ymm2	/* square */
	vmulpd	%ymm3, %ymm3, %ymm3
	vaddpd	%ymm2, %ymm0, %ymm0	/* accumulate */
	vaddpd	%ymm3, %ymm1, %ymm1

	jmp	.Lloop8

	/* ---- leftover block(s) of 4 doubles ---------------------------- */
.Lloop4:
	cmpq	$4, %rcx
	jb	.Lscalar

	vmovupd	(%rsi), %ymm2
	addq	$32, %rsi
	subq	$4, %rcx
	vmulpd	%ymm2, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	/* ---- scalar tail (0..3 elements) ------------------------------- */
.Lscalar:
	vxorpd	%xmm2, %xmm2, %xmm2	/* xmm2 = [tail_sum, 0.0] */
	testq	%rcx, %rcx
	je	.Lreduce

.Ltail:
	vmovsd	(%rsi), %xmm3
	addq	$8, %rsi
	vmulsd	%xmm3, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	decq	%rcx
	jne	.Ltail

	/* ---- horizontal reduction and square root ---------------------- */
.Lreduce:
	vaddpd	%ymm1, %ymm0, %ymm0	/* ymm0 = acc0 + acc1 */
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	/* [a0+a2, a1+a3] */
	vaddpd	%xmm2, %xmm0, %xmm0	/* add the scalar tail sum */
	vhaddpd	%xmm0, %xmm0, %xmm0	/* xmm0[0] = total sum */
	vsqrtsd	%xmm0, %xmm0, %xmm0	/* return sqrt(sum) in %xmm0 */
	ret

	.size	nrm2, .-nrm2
	.section	.note.GNU-stack,"",@progbits
