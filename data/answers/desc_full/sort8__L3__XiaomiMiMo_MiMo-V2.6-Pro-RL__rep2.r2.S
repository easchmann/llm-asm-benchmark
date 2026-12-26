/*
 * void sort8(long n, long *a);
 *
 * Sorts every consecutive group of 8 longs of a[] into ascending
 * order, in place.
 *
 * System V x86-64: n in %rdi, a in %rsi.   AT&T syntax, AVX2 (no AVX-512).
 * No calls, no stack usage.  n is a positive multiple of 8.
 *
 * Per block of 8 elements:
 *   1. sort4(a[0..3])  ascending
 *   2. sort4(a[4..7])  ascending, then reversed -> descending
 *   3. bitonic merge (distance 4): lo[i] = min(x[i], x[7-i]), hi[i] = max(...)
 *   4. bitonic4(lo), bitonic4(hi)
 *
 * One 64-bit compare/exchange step of the lane pairs given by a shuffle:
 *      vpermq / vpshufd   -> partner vector                       (%ymm2)
 *      vpcmpgtq           -> mask  = (x > partner), signed        (%ymm3)
 *      vpblendvb          -> elementwise min (%ymm4) and max (%ymm5)
 *      vpblendd           -> min into low lane(s), max into high lane(s)
 */

	.text

	.p2align 5
	.globl	sort8
	.type	sort8, @function
sort8:
	testq	%rdi, %rdi
	jle	.Ldone

	movq	%rsi, %rax			/* cursor into a[]    */
	movq	%rdi, %rcx			/* elements remaining */

	.p2align 4
.Lloop:
	vmovdqu	(%rax),   %ymm0			/* x0 x1 x2 x3 */
	vmovdqu	32(%rax), %ymm1			/* x4 x5 x6 x7 */

	/* ============ sort4(%ymm0): (0,2)(1,3) (0,1)(2,3) (1,2) ======= */

	/* CE (0,2)(1,3): vpermq 0x4e -> partner[0,1,2,3] = x[2,3,0,1] */
	vpermq		$0x4e, %ymm0, %ymm2
	vpcmpgtq	%ymm2, %ymm0, %ymm3		/* mask = (x > partner) */
	vpblendvb	%ymm3, %ymm2, %ymm0, %ymm4	/* min */
	vpblendvb	%ymm3, %ymm0, %ymm2, %ymm5	/* max */
	vpblendd	$0xf0, %ymm5, %ymm4, %ymm0	/* 0,1=min | 2,3=max */

	/* CE (0,1)(2,3): vpshufd 0x4e -> swap qwords in each 128-bit half */
	vpshufd		$0x4e, %ymm0, %ymm2
	vpcmpgtq	%ymm2, %ymm0, %ymm3
	vpblendvb	%ymm3, %ymm2, %ymm0, %ymm4
	vpblendvb	%ymm3, %ymm0, %ymm2, %ymm5
	vpblendd	$0xcc, %ymm5, %ymm4, %ymm0	/* 0,2=min | 1,3=max */

	/* CE (1,2): vpermq 0xd8 -> partner = x with lanes 1 and 2 swapped */
	vpermq		$0xd8, %ymm0, %ymm2
	vpcmpgtq	%ymm2, %ymm0, %ymm3
	vpblendvb	%ymm3, %ymm2, %ymm0, %ymm4
	vpblendvb	%ymm3, %ymm0, %ymm2, %ymm5
	vpblendd	$0x30, %ymm5, %ymm4, %ymm0	/* 1=min | 2=max */

	/* ============ sort4(%ymm1) =================================== */

	vpermq		$0x4e, %ymm1, %ymm2
	vpcmpgtq	%ymm2, %ymm1, %ymm3
	vpblendvb	%ymm3, %ymm2, %ymm1, %ymm4
	vpblendvb	%ymm3, %ymm1, %ymm2, %ymm5
	vpblendd	$0xf0, %ymm5, %ymm4, %ymm1

	vpshufd		$0x4e, %ymm1, %ymm2
	vpcmpgtq	%ymm2, %ymm1, %ymm3
	vpblendvb	%ymm3, %ymm2, %ymm1, %ymm4
	vpblendvb	%ymm3, %ymm1, %ymm2, %ymm5
	vpblendd	$0xcc, %ymm5, %ymm4, %ymm1

	vpermq		$0xd8, %ymm1, %ymm2
	vpcmpgtq	%ymm2, %ymm1, %ymm3
	vpblendvb	%ymm3, %ymm2, %ymm1, %ymm4
	vpblendvb	%ymm3, %ymm1, %ymm2, %ymm5
	vpblendd	$0x30, %ymm5, %ymm4, %ymm1

	vpermq		$0x1b, %ymm1, %ymm1	/* ascending -> descending */

	/* ==== bitonic merge of the two halves (distance 4) =========== */
	vpcmpgtq	%ymm1, %ymm0, %ymm3		/* mask = (low > high) */
	vpblendvb	%ymm3, %ymm1, %ymm0, %ymm6	/* lo = min */
	vpblendvb	%ymm3, %ymm0, %ymm1, %ymm7	/* hi = max */

	/* ==== bitonic4(%ymm6): (0,2)(1,3) (0,1)(2,3) ================= */
	vpermq		$0x4e, %ymm6, %ymm2
	vpcmpgtq	%ymm2, %ymm6, %ymm3
	vpblendvb	%ymm3, %ymm2, %ymm6, %ymm4
	vpblendvb	%ymm3, %ymm6, %ymm2, %ymm5
	vpblendd	$0xf0, %ymm5, %ymm4, %ymm6

	vpshufd		$0x4e, %ymm6, %ymm2
	vpcmpgtq	%ymm2, %ymm6, %ymm3
	vpblendvb	%ymm3, %ymm2, %ymm6, %ymm4
	vpblendvb	%ymm3, %ymm6, %ymm2, %ymm5
	vpblendd	$0xcc, %ymm5, %ymm4, %ymm6

	/* ==== bitonic4(%ymm7): (0,2)(1,3) (0,1)(2,3) ================= */
	vpermq		$0x4e, %ymm7, %ymm2
	vpcmpgtq	%ymm2, %ymm7, %ymm3
	vpblendvb	%ymm3, %ymm2, %ymm7, %ymm4
	vpblendvb	%ymm3, %ymm7, %ymm2, %ymm5
	vpblendd	$0xf0, %ymm5, %ymm4, %ymm7

	vpshufd		$0x4e, %ymm7, %ymm2
	vpcmpgtq	%ymm2, %ymm7, %ymm3
	vpblendvb	%ymm3, %ymm2, %ymm7, %ymm4
	vpblendvb	%ymm3, %ymm7, %ymm2, %ymm5
	vpblendd	$0xcc, %ymm5, %ymm4, %ymm7

	vmovdqu	%ymm6, (%rax)
	vmovdqu	%ymm7, 32(%rax)

	addq	$64, %rax
	subq	$8, %rcx
	jg	.Lloop

.Ldone:
	vzeroupper
	ret

	.size	sort8, .-sort8

	.section	.note.GNU-stack,"",@progbits
