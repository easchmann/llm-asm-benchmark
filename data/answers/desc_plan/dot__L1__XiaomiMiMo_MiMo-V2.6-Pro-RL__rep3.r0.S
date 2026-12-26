/*
 *  double dot(long n, const double *x, const double *y);
 *
 *  Returns sum_{i=0}^{n-1} x[i] * y[i], starting from 0.
 *  n >= 1 (runtime value, any size).
 *
 *  System V AMD64 ABI:
 *      %rdi = n        (elements)
 *      %rsi = x        (pointer to n doubles)
 *      %rdx = y        (pointer to n doubles)
 *      result returned in the low double of %xmm0
 *
 *  Strategy: four nested stages consuming elements in strictly increasing
 *  order, so no load ever crosses the end of either array:
 *      stage A  : 16 elements / iteration  (4 x 256-bit vectors per array)
 *      stage B  :  4 elements / iteration  (1 x 256-bit vector per array)
 *      stage C  :  2 elements / iteration  (1 x 128-bit vector per array)
 *      stage D  :  1 element               (scalar tail, odd n only)
 *
 *  No stack, no callee-saved registers, no calls.  AVX (VEX) only.
 */

	.text
	.globl	dot
	.type	dot, @function

	.p2align 4
dot:
	/* %rcx = number of elements still to be consumed */
	movq	%rdi, %rcx

	/* accumulators */
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm4, %ymm4, %ymm4
	vxorpd	%xmm5, %xmm5, %xmm5
	vxorpd	%xmm6, %xmm6, %xmm6

	.p2align 4
/* ---------------- stage A : 16 elements per iteration ---------------- */
.Lmain:
	cmpq	$16, %rcx
	jb	.Lfour

	vmovupd	0(%rsi),   %ymm8
	vmovupd	32(%rsi),  %ymm9
	vmovupd	64(%rsi),  %ymm10
	vmovupd	96(%rsi),  %ymm11

	vmovupd	0(%rdx),   %ymm12
	vmovupd	32(%rdx),  %ymm13
	vmovupd	64(%rdx),  %ymm14
	vmovupd	96(%rdx),  %ymm15

	vmulpd	%ymm12, %ymm8,  %ymm8
	vmulpd	%ymm13, %ymm9,  %ymm9
	vmulpd	%ymm14, %ymm10, %ymm10
	vmulpd	%ymm15, %ymm11, %ymm11

	vaddpd	%ymm8,  %ymm0, %ymm0
	vaddpd	%ymm9,  %ymm1, %ymm1
	vaddpd	%ymm10, %ymm2, %ymm2
	vaddpd	%ymm11, %ymm3, %ymm3

	addq	$128, %rsi
	addq	$128, %rdx
	subq	$16,  %rcx
	jmp	.Lmain

	.p2align 4
/* ---------------- stage B : 4 elements per iteration ----------------- */
.Lfour:
	cmpq	$4, %rcx
	jb	.Ltwo

	vmovupd	0(%rsi), %ymm8
	vmovupd	0(%rdx), %ymm9
	vmulpd	%ymm9, %ymm8, %ymm8
	vaddpd	%ymm8, %ymm4, %ymm4

	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4,  %rcx
	jmp	.Lfour

	.p2align 4
/* ---------------- stage C : 2 elements per iteration ----------------- */
.Ltwo:
	cmpq	$2, %rcx
	jb	.Lone

	vmovupd	0(%rsi), %xmm8
	vmovupd	0(%rdx), %xmm9
	vmulpd	%xmm9, %xmm8, %xmm8
	vaddpd	%xmm8, %xmm5, %xmm5

	addq	$16, %rsi
	addq	$16, %rdx
	subq	$2,  %rcx
	jmp	.Ltwo

	.p2align 4
/* ---------------- stage D : single remaining element ----------------- */
.Lone:
	testq	%rcx, %rcx
	jz	.Lreduce

	vmovsd	0(%rsi), %xmm8
	vmovsd	0(%rdx), %xmm9
	vmulsd	%xmm9, %xmm8, %xmm8
	vaddsd	%xmm8, %xmm6, %xmm6

/* ---------------- horizontal reduction ------------------------------- */
.Lreduce:
	/* main 16-wide accumulators: 4 x 4 doubles -> 4 doubles */
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	/* 4 doubles -> 2 doubles -> 1 double */
	vextractf128	$1, %ymm0, %xmm8
	vaddpd	%xmm8, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm8
	vaddsd	%xmm8, %xmm0, %xmm0

	/* stage B accumulator: 4 doubles -> 1 double, add in */
	vextractf128	$1, %ymm4, %xmm8
	vaddpd	%xmm8, %ymm4, %xmm4
	vunpckhpd	%xmm4, %xmm4, %xmm8
	vaddsd	%xmm8, %xmm4, %xmm9
	vaddsd	%xmm9, %xmm0, %xmm0

	/* stage C accumulator: 2 doubles -> 1 double, add in */
	vunpckhpd	%xmm5, %xmm5, %xmm8
	vaddsd	%xmm8, %xmm5, %xmm9
	vaddsd	%xmm9, %xmm0, %xmm0

	/* stage D scalar accumulator, add in */
	vaddsd	%xmm6, %xmm0, %xmm0

	vzeroupper
	ret

	.size	dot, .-dot

	.section	.note.GNU-stack,"",@progbits
