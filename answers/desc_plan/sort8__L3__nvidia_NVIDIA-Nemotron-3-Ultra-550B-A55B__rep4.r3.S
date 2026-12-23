/*
 * sort8 - Sort each consecutive group of 8 long integers in place.
 * AVX2 implementation using a sorting network (bitonic merge).
 *
 * Calling convention (System V AMD64 ABI):
 *   rdi = n (number of elements, multiple of 8)
 *   rsi = a (pointer to array of long)
 */
	.text
	.balign 32
	.globl	sort8
	.type	sort8,@function
sort8:
	/* rdi = n, rsi = a */
	testq	%rdi, %rdi
	jz	.Lend

	.balign 16
.Lloop:
	/* Load 8 elements (64 bytes) into ymm1 (first 4) and ymm2 (last 4) */
	vmovdqu	(%rsi), %ymm1
	vmovdqu	32(%rsi), %ymm2

	/* ===== Sort 4 elements within ymm1 (lanes 0..3) ===== */
	/* Stage 1: compare-exchange (0,1) and (2,3) */
	vpermq	$0x11, %ymm1, %ymm3		/* swap lanes 0<->1, 2<->3 */
	vpcmpgtq	%ymm3, %ymm1, %ymm0		/* mask = (ymm1 > ymm3) */
	vblendvpd	%ymm3, %ymm1, %ymm4		/* min = blend(ymm1, ymm3, mask) */
	vblendvpd	%ymm1, %ymm3, %ymm5		/* max = blend(ymm3, ymm1, mask) */
	vblendpd	$0xA, %ymm4, %ymm5, %ymm1	/* interleave min/max: 1010 */

	/* Stage 2: compare-exchange (0,2) and (1,3) */
	vperm2i128	$0x01, %ymm1, %ymm1, %ymm3	/* swap 128-bit halves */
	vpcmpgtq	%ymm3, %ymm1, %ymm0
	vblendvpd	%ymm3, %ymm1, %ymm4
	vblendvpd	%ymm1, %ymm3, %ymm5
	vblendpd	$0xC, %ymm4, %ymm5, %ymm1	/* 1100: min,min,max,max */

	/* Stage 3: compare-exchange (1,2) */
	vextracti128	$0, %ymm1, %xmm3		/* low half = lanes 0,1 */
	vextracti128	$1, %ymm1, %xmm4		/* high half = lanes 2,3 */
	vshufpd	$0x3, %xmm3, %xmm3, %xmm5	/* xmm5 = [lane1, lane1] */
	vpcmpgtq	%xmm4, %xmm5, %xmm0		/* mask = (xmm5 > xmm4) = (lane1 > lane2) */
	vblendvpd	%xmm4, %xmm5, %xmm6		/* min = blend(xmm5, xmm4, mask) */
	vblendvpd	%xmm5, %xmm4, %xmm7		/* max = blend(xmm4, xmm5, mask) */
	/* put min into lane1 of xmm3 */
	vshufpd	$0x0, %xmm6, %xmm6, %xmm6	/* duplicate min to both lanes */
	vblendpd	$0x2, %xmm3, %xmm6, %xmm3	/* lane0 from xmm3, lane1 from xmm6 */
	/* put max into lane0 of xmm4 */
	vshufpd	$0x0, %xmm7, %xmm7, %xmm7	/* duplicate max to both lanes */
	vblendpd	$0x1, %xmm4, %xmm7, %xmm4	/* lane0 from xmm7, lane1 from xmm4 */
	vinserti128	$0, %xmm3, %ymm1, %ymm1
	vinserti128	$1, %xmm4, %ymm1, %ymm1

	/* ===== Sort 4 elements within ymm2 (identical sequence) ===== */
	vpermq	$0x11, %ymm2, %ymm3
	vpcmpgtq	%ymm3, %ymm2, %ymm0
	vblendvpd	%ymm3, %ymm2, %ymm4
	vblendvpd	%ymm2, %ymm3, %ymm5
	vblendpd	$0xA, %ymm4, %ymm5, %ymm2

	vperm2i128	$0x01, %ymm2, %ymm2, %ymm3
	vpcmpgtq	%ymm3, %ymm2, %ymm0
	vblendvpd	%ymm3, %ymm2, %ymm4
	vblendvpd	%ymm2, %ymm3, %ymm5
	vblendpd	$0xC, %ymm4, %ymm5, %ymm2

	vextracti128	$0, %ymm2, %xmm3
	vextracti128	$1, %ymm2, %xmm4
	vshufpd	$0x3, %xmm3, %xmm3, %xmm5
	vpcmpgtq	%xmm4, %xmm5, %xmm0
	vblendvpd	%xmm4, %xmm5, %xmm6
	vblendvpd	%xmm5, %xmm4, %xmm7
	vshufpd	$0x0, %xmm6, %xmm6, %xmm6
	vblendpd	$0x2, %xmm3, %xmm6, %xmm3
	vshufpd	$0x0, %xmm7, %xmm7, %xmm7
	vblendpd	$0x1, %xmm4, %xmm7, %xmm4
	vinserti128	$0, %xmm3, %ymm2, %ymm2
	vinserti128	$1, %xmm4, %ymm2, %ymm2

	/* ===== Bitonic merge of the two sorted halves ===== */
	/* Step a: cross compare-exchange (0,4),(1,5),(2,6),(3,7) */
	vpcmpgtq	%ymm2, %ymm1, %ymm0
	vblendvpd	%ymm2, %ymm1, %ymm3		/* min */
	vblendvpd	%ymm1, %ymm2, %ymm4		/* max */
	vmovdqa	%ymm3, %ymm1
	vmovdqa	%ymm4, %ymm2

	/* Step b: within each half, compare-exchange (0,2) and (1,3) */
	/* ymm1 */
	vperm2i128	$0x01, %ymm1, %ymm1, %ymm3
	vpcmpgtq	%ymm3, %ymm1, %ymm0
	vblendvpd	%ymm3, %ymm1, %ymm4
	vblendvpd	%ymm1, %ymm3, %ymm5
	vblendpd	$0xC, %ymm4, %ymm5, %ymm1
	/* ymm2 */
	vperm2i128	$0x01, %ymm2, %ymm2, %ymm3
	vpcmpgtq	%ymm3, %ymm2, %ymm0
	vblendvpd	%ymm3, %ymm2, %ymm4
	vblendvpd	%ymm2, %ymm3, %ymm5
	vblendpd	$0xC, %ymm4, %ymm5, %ymm2

	/* Step c: within each half, compare-exchange (0,1) and (2,3) */
	/* ymm1 */
	vpermq	$0x11, %ymm1, %ymm3
	vpcmpgtq	%ymm3, %ymm1, %ymm0
	vblendvpd	%ymm3, %ymm1, %ymm4
	vblendvpd	%ymm1, %ymm3, %ymm5
	vblendpd	$0xA, %ymm4, %ymm5, %ymm1
	/* ymm2 */
	vpermq	$0x11, %ymm2, %ymm3
	vpcmpgtq	%ymm3, %ymm2, %ymm0
	vblendvpd	%ymm3, %ymm2, %ymm4
	vblendvpd	%ymm2, %ymm3, %ymm5
	vblendpd	$0xA, %ymm4, %ymm5, %ymm2

	/* Store sorted group back */
	vmovdqu	%ymm1, (%rsi)
	vmovdqu	%ymm2, 32(%rsi)

	/* Next group */
	addq	$64, %rsi
	subq	$8, %rdi
	jnz	.Lloop

.Lend:
	vzeroupper
	ret
	.size	sort8, .-sort8
