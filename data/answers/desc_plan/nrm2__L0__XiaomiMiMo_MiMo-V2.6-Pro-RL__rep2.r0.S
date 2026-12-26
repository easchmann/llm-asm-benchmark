/*
 *  double nrm2(long n, const double *x);
 *
 *  x86-64 System V (args: n in %rdi, x in %rsi, result in %xmm0).
 *  Leaf function: no calls, no stack frame, no callee-saved registers used.
 *
 *  Usage of AVX (256-bit) packed doubles for the bulk of the work, an AVX2-era
 *  AVX masked load (vmaskmovpd) for the last 0..3 elements so that nothing
 *  beyond element n-1 is ever read, and a scalar AVX double sqrt at the end.
 *
 *  Loop structure for n elements:
 *      nb = n >> 4       -> main loop, 16 doubles (128 bytes) per iteration
 *      nq = (n & 15) >> 2-> tail, 4 doubles (32 bytes) per iteration
 *      k  = n & 3        -> last 1..3 elements, masked load (skipped if 0)
 *  nb*16 + nq*4 + k == n exactly.
 */

	.file	"nrm2.S"

	.text
	.globl	nrm2
	.type	nrm2, @function
	.p2align 4
nrm2:
	/* ---- Step A: setup ---------------------------------------------- */
	vxorpd	%xmm10, %xmm10, %xmm10		/* s = 0.0 (scalar accumulator) */

	movq	%rsi, %rcx			/* rcx = p = x (advancing ptr)  */
	movq	%rdi, %rax
	shrq	$4, %rax			/* rax = nb = n >> 4            */
	movl	%edi, %r8d
	andl	$15, %r8d
	shrq	$2, %r8				/* r8  = nq = (n & 15) >> 2     */
	movl	%edi, %edx
	andl	$3, %edx			/* rdx = k  = n & 3             */

	/* four independent vector accumulators, zeroed even when nb == 0
	   so the reduction below is harmless (adds 0.0) in every case */
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	testq	%rax, %rax
	jz	.Lmain_end

	/* ---- Step B: main loop, 16 doubles / 128 bytes per iteration ---- */
	.p2align 4
.Lmain:
	vmovupd	(%rcx),  %ymm4
	vmovupd	32(%rcx), %ymm5
	vmovupd	64(%rcx), %ymm6
	vmovupd	96(%rcx), %ymm7

	vmulpd	%ymm4, %ymm4, %ymm4		/* x*x (no FMA available) */
	vmulpd	%ymm5, %ymm5, %ymm5
	vmulpd	%ymm6, %ymm6, %ymm6
	vmulpd	%ymm7, %ymm7, %ymm7

	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3

	addq	$128, %rcx
	decq	%rax
	jnz	.Lmain

.Lmain_end:
	/* ---- Step C: reduce acc0..acc3 to one scalar -------------------- */
	vaddpd	%ymm1, %ymm0, %ymm0		/* acc0 + acc1            */
	vaddpd	%ymm3, %ymm2, %ymm2		/* acc2 + acc3            */
	vaddpd	%ymm2, %ymm0, %ymm0		/* 4 lanes s0..s3         */
	vextractf128	$1, %ymm0, %xmm1	/* (s2, s3)               */
	vaddpd	%xmm1, %xmm0, %xmm0		/* (s0+s2, s1+s3)         */
	vunpckhpd	%xmm0, %xmm0, %xmm1	/* xmm1 = (s1+s3, s1+s3)  */
	vaddsd	%xmm1, %xmm0, %xmm0		/* sum of all 4 lanes     */
	vaddsd	%xmm0, %xmm10, %xmm10		/* s += main subtotal     */

	/* ---- Step D: tail groups of 4 doubles (32 bytes) ---------------- */
	vxorpd	%ymm0, %ymm0, %ymm0		/* tail accumulator */
	testq	%r8, %r8
	jz	.Ltail4_end

	.p2align 4
.Ltail4:
	vmovupd	(%rcx), %ymm1
	vmulpd	%ymm1, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$32, %rcx
	decq	%r8
	jnz	.Ltail4

.Ltail4_end:
	/* ---- Step E: last k = n & 3 elements, masked load --------------- */
	testl	%edx, %edx
	jz	.Ltail0_end

	leaq	mask_table(%rip), %r9
	shlq	$5, %rdx			/* rdx = k * 32 (byte offset) */
	addq	%rdx, %r9
	vmovupd	(%r9), %ymm2			/* ymm2 = mask for k lanes    */
	vmaskmovpd (%rcx), %ymm2, %ymm1		/* reads only the k live lanes */
	vmulpd	%ymm1, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

.Ltail0_end:
	/* ---- Step F: reduce the tail accumulator, take sqrt ------------- */
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm10, %xmm10		/* s = sum of all squares */

	vsqrtsd	%xmm10, %xmm10, %xmm0		/* result = sqrt(s)       */
	vzeroupper
	ret
	.size	nrm2, .-nrm2

	/* Mask table for vmaskmovpd: entry k has the low k lanes all-ones
	   (MSB set => those elements are loaded) and the rest zero.  Each
	   entry is 32 bytes so entry k is at mask_table + 32*k.            */
	.section	.rodata
	.p2align	5
mask_table:
	.quad	0, 0, 0, 0		/* k = 0 (never used)   */
	.quad	-1, 0, 0, 0		/* k = 1                */
	.quad	-1, -1, 0, 0		/* k = 2                */
	.quad	-1, -1, -1, 0		/* k = 3                */

	.section	.note.GNU-stack,"",@progbits
