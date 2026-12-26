/*
 * nrm2(long n, const double *x)  --  sqrt(sum_{i} x[i]^2)
 *
 * x86-64, System V ABI (n in %rdi, x in %rsi, result in %xmm0),
 * GNU assembler, AT&T syntax.  SSE2 / AVX / AVX2 only (no AVX-512).
 * No calls, no stack frame, no callee-saved registers touched.
 *
 * Register map:
 *   %rdx      running pointer p
 *   %rax      endA = x + (n & ~15)*8   stop of the 16-element unrolled loop
 *   %rcx      endB = x + (n &  ~3)*8   stop of the 4-element vector loop
 *   %r8       endC = x +      n *8     end of the array (scalar tail stop)
 *   %ymm0..3  accumulators for the unrolled loop
 *   %ymm8     accumulator for the residual 4-wide loop   (separate reg: it
 *             must survive until the final reduction, so it must NOT alias
 *             any accumulator of the unrolled loop)
 *   %xmm9     accumulator for the scalar tail (0..3 elements), %xmm10 temp
 *   %ymm4..5  vector temps
 *
 * Safety: every load stays strictly inside x[0 .. n-1]; alignment is not
 * assumed, so unaligned loads are used throughout.
 */

	.file	"nrm2.S"
	.text
	.globl	nrm2
	.type	nrm2, @function
	.p2align 5
nrm2:
	/* ---- bound pointers ------------------------------------------- */
	movq	%rdi, %rax
	andq	$-16, %rax			/* n & ~15 (number of 16-blocks) */
	leaq	(%rsi,%rax,8), %rax		/* endA */

	movq	%rdi, %rcx
	andq	$-4, %rcx			/* n & ~3  (number of 4-blocks)  */
	leaq	(%rsi,%rcx,8), %rcx		/* endB */

	leaq	(%rsi,%rdi,8), %r8		/* endC = one past the last elem */

	movq	%rsi, %rdx			/* p = x */

	/* ---- zero all accumulators ----------------------------------- */
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm8, %ymm8, %ymm8
	vxorpd	%xmm9, %xmm9, %xmm9

	/* ---- Phase A: 16 doubles (128 bytes) per iteration ------------ */
	.p2align 5
.LA_test:
	cmpq	%rax, %rdx
	jae	.LA_end

	vmovupd	(%rdx), %ymm4
	vmovupd	32(%rdx), %ymm5
	vmulpd	%ymm4, %ymm4, %ymm4
	vmulpd	%ymm5, %ymm5, %ymm5
	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm1, %ymm1

	vmovupd	64(%rdx), %ymm4
	vmovupd	96(%rdx), %ymm5
	vmulpd	%ymm4, %ymm4, %ymm4
	vmulpd	%ymm5, %ymm5, %ymm5
	vaddpd	%ymm4, %ymm2, %ymm2
	vaddpd	%ymm5, %ymm3, %ymm3

	addq	$128, %rdx
	jmp	.LA_test
.LA_end:

	/* ---- Phase B: 4 doubles (32 bytes) per iteration -------------- */
	.p2align 5
.LB_test:
	cmpq	%rcx, %rdx
	jae	.LB_end

	vmovupd	(%rdx), %ymm4
	vmulpd	%ymm4, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm8, %ymm8

	addq	$32, %rdx
	jmp	.LB_test
.LB_end:

	/* ---- Phase C: scalar tail, 0..3 elements ---------------------- */
	.p2align 5
.LC_test:
	cmpq	%r8, %rdx
	jae	.LC_end

	vmovsd	(%rdx), %xmm10
	vmulsd	%xmm10, %xmm10, %xmm10
	vaddsd	%xmm10, %xmm9, %xmm9

	addq	$8, %rdx
	jmp	.LC_test
.LC_end:

	/* ---- horizontal reduction ------------------------------------- */
	vaddpd	%ymm1, %ymm0, %ymm0		/* [a0 a1 a2 a3] */
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	vextractf128	$1, %ymm0, %xmm1	/* upper half */
	vaddpd	%xmm1, %xmm0, %xmm0		/* [a0+a2, a1+a3] */
	vshufpd	$1, %xmm0, %xmm0, %xmm2		/* both sources equal: swap */
	vaddsd	%xmm2, %xmm0, %xmm0		/* scalar sum of Phase A */

	vextractf128	$1, %ymm8, %xmm3
	vaddpd	%xmm3, %xmm8, %xmm8
	vshufpd	$1, %xmm8, %xmm8, %xmm4
	vaddsd	%xmm4, %xmm8, %xmm8		/* scalar sum of Phase B */

	vaddsd	%xmm8, %xmm0, %xmm0		/* + Phase B */
	vaddsd	%xmm9, %xmm0, %xmm0		/* + scalar tail */

	/* ---- one square root ----------------------------------------- */
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vzeroupper
	ret

	.size	nrm2, .-nrm2

	.section	.note.GNU-stack,"",@progbits
