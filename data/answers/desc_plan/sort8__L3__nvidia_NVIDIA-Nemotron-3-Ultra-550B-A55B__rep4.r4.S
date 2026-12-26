/*
 * sort8 - Sort each consecutive group of 8 long integers in place.
 * AVX2 implementation using bitonic sorting network.
 *
 * Calling convention (System V AMD64 ABI):
 *   rdi = n (number of elements, positive multiple of 8)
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
	/* Load 8 elements (64 bytes) into ymm0 (first 4) and ymm1 (last 4) */
	vmovdqu	(%rsi), %ymm0
	vmovdqu	32(%rsi), %ymm1

	/* ===== Sort ymm0 ascending (4 elements) ===== */
	/* Stage 1: compare-exchange (0,1) and (2,3) */
	vpermq		$0x11, %ymm0, %ymm2		/* swap lanes 0<->1, 2<->3 */
	vpcmpgtq	%ymm2, %ymm0, %ymm3		/* mask = (ymm0 > ymm2) */
	vblendvpd	%ymm3, %ymm2, %ymm0, %ymm4	/* min = blend(ymm0, ymm2, mask) */
	vblendvpd	%ymm3, %ymm0, %ymm2, %ymm5	/* max = blend(ymm2, ymm0, mask) */
	vblendpd	$0xA, %ymm4, %ymm5, %ymm0	/* interleave min/max */

	/* Stage 2: compare-exchange (0,2) and (1,3) */
	vperm2i128	$0x01, %ymm0, %ymm0, %ymm2	/* swap 128-bit halves */
	vpcmpgtq	%ymm2, %ymm0, %ymm3
	vblendvpd	%ymm3, %ymm2, %ymm0, %ymm4
	vblendvpd	%ymm3, %ymm0, %ymm2, %ymm5
	vblendpd	$0xC, %ymm4, %ymm5, %ymm0	/* 1100: min,min,max,max */

	/* Stage 3: compare-exchange (1,2) */
	vextracti128	$0, %ymm0, %xmm2		/* low half = lanes 0,1 */
	vextracti128	$1, %ymm0, %xmm3		/* high half = lanes 2,3 */
	vshufpd		$0x3, %xmm2, %xmm2, %xmm4	/* xmm4 = [lane1, lane1] */
	vpcmpgtq	%xmm3, %xmm4, %xmm0		/* mask = (xmm4 > xmm3) = (lane1 > lane2) */
	vblendvpd	%xmm0, %xmm3, %xmm4, %xmm5	/* min = blend(xmm4, xmm3, mask) */
	vblendvpd	%xmm0, %xmm4, %xmm3, %xmm6	/* max = blend(xmm3, xmm4, mask) */
	vshufpd		$0x0, %xmm5, %xmm5, %xmm5	/* duplicate min */
	vblendpd	$0x2, %xmm2, %xmm5, %xmm2	/* lane0 from xmm2, lane1 from min */
	vshufpd		$0x0, %xmm6, %xmm6, %xmm6	/* duplicate max */
	vblendpd	$0x1, %xmm6, %xmm3, %xmm3	/* lane0 from max, lane1 from xmm3 */
	vinserti128	$0, %xmm2, %ymm0, %ymm0
	vinserti128	$1, %xmm3, %ymm0, %ymm0

	/* ===== Sort ymm1 descending (4 elements) ===== */
	/* We sort ascending then reverse lanes to get descending */
	/* Stage 1: compare-exchange (0,1) and (2,3) */
	vpermq		$0x11, %ymm1, %ymm2
	vpcmpgtq	%ymm2, %ymm1, %ymm3
	vblendvpd	%ymm3, %ymm2, %ymm1, %ymm4
	vblendvpd	%ymm3, %ymm1, %ymm2, %ymm5
	vblendpd	$0xA, %ymm4, %ymm5, %ymm1

	/* Stage 2: compare-exchange (0,2) and (1,3) */
	vperm2i128	$0x01, %ymm1, %ymm1, %ymm2
	vpcmpgtq	%ymm2, %ymm1, %ymm3
	vblendvpd	%ymm3, %ymm2, %ymm1, %ymm4
	vblendvpd	%ymm3, %ymm1, %ymm2, %ymm5
	vblendpd	$0xC, %ymm4, %ymm5, %ymm1

	/* Stage 3: compare-exchange (1,2) */
	vextracti128	$0, %ymm1, %xmm2
	vextracti128	$1, %ymm1, %xmm3
	vshufpd		$0x3, %xmm2, %xmm2, %xmm4
	vpcmpgtq	%xmm3, %xmm4, %xmm0
	vblendvpd	%xmm0, %xmm3, %xmm4, %xmm5
	vblendvpd	%xmm0, %xmm4, %xmm3, %xmm6
	vshufpd		$0x0, %xmm5, %xmm5, %xmm5
	vblendpd	$0x2, %xmm2, %xmm5, %xmm2
	vshufpd		$0x0, %xmm6, %xmm6, %xmm6
	vblendpd	$0x1, %xmm6, %xmm3, %xmm3
	vinserti128	$0, %xmm2, %ymm1, %ymm1
	vinserti128	$1, %xmm3, %ymm1, %ymm1

	/* Reverse ymm1 to make it descending (lanes 3,2,1,0) */
	vpermq		$0x1B, %ymm1, %ymm1

	/* ===== Bitonic merge: ymm0 (asc) and ymm1 (desc) -> sorted ascending ===== */
	/* Step 1: cross compare-exchange (0,4),(1,5),(2,6),(3,7) */
	vpcmpgtq	%ymm1, %ymm0, %ymm2		/* mask = (ymm0 > ymm1) */
	vblendvpd	%ymm2, %ymm1, %ymm0, %ymm3	/* min */
	vblendvpd	%ymm2, %ymm0, %ymm1, %ymm4	/* max */
	vmovdqa		%ymm3, %ymm0
	vmovdqa		%ymm4, %ymm1

	/* Step 2: sort ymm0 (now bitonic 4) ascending */
	/* Stage 1 */
	vpermq		$0x11, %ymm0, %ymm2
	vpcmpgtq	%ymm2, %ymm0, %ymm3
	vblendvpd	%ymm3, %ymm2, %ymm0, %ymm4
	vblendvpd	%ymm3, %ymm0, %ymm2, %ymm5
	vblendpd	$0xA, %ymm4, %ymm5, %ymm0
	/* Stage 2 */
	vperm2i128	$0x01, %ymm0, %ymm0, %ymm2
	vpcmpgtq	%ymm2, %ymm0, %ymm3
	vblendvpd	%ymm3, %ymm2, %ymm0, %ymm4
	vblendvpd	%ymm3, %ymm0, %ymm2, %ymm5
	vblendpd	$0xC, %ymm4, %ymm5, %ymm0
	/* Stage 3 */
	vextracti128	$0, %ymm0, %xmm2
	vextracti128	$1, %ymm0, %xmm3
	vshufpd		$0x3, %xmm2, %xmm2, %xmm4
	vpcmpgtq	%xmm3, %xmm4, %xmm0
	vblendvpd	%xmm0, %xmm3, %xmm4, %xmm5
	vblendvpd	%xmm0, %xmm4, %xmm3, %xmm6
	vshufpd		$0x0, %xmm5, %xmm5, %xmm5
	vblendpd	$0x2, %xmm2, %xmm5, %xmm2
	vshufpd		$0x0, %xmm6, %xmm6, %xmm6
	vblendpd	$0x1, %xmm6, %xmm3, %xmm3
	vinserti128	$0, %xmm2, %ymm0, %ymm0
	vinserti128	$1, %xmm3, %ymm0, %ymm0

	/* Step 3: sort ymm1 (now bitonic 4) ascending */
	/* Stage 1 */
	vpermq		$0x11, %ymm1, %ymm2
	vpcmpgtq	%ymm2, %ymm1, %ymm3
	vblendvpd	%ymm3, %ymm2, %ymm1, %ymm4
	vblendvpd	%ymm3, %ymm1, %ymm2, %ymm5
	vblendpd	$0xA, %ymm4, %ymm5, %ymm1
	/* Stage 2 */
	vperm2i128	$0x01, %ymm1, %ymm1, %ymm2
	vpcmpgtq	%ymm2, %ymm1, %ymm3
	vblendvpd	%ymm3, %ymm2, %ymm1, %ymm4
	vblendvpd	%ymm3, %ymm1, %ymm2, %ymm5
	vblendpd	$0xC, %ymm4, %ymm5, %ymm1
	/* Stage 3 */
	vextracti128	$0, %ymm1, %xmm2
	vextracti128	$1, %ymm1, %xmm3
	vshufpd		$0x3, %xmm2, %xmm2, %xmm4
	vpcmpgtq	%xmm3, %xmm4, %xmm0
	vblendvpd	%xmm0, %xmm3, %xmm4, %xmm5
	vblendvpd	%xmm0, %xmm4, %xmm3, %xmm6
	vshufpd		$0x0, %xmm5, %xmm5, %xmm5
	vblendpd	$0x2, %xmm2, %xmm5, %xmm2
	vshufpd		$0x0, %xmm6, %xmm6, %xmm6
	vblendpd	$0x1, %xmm6, %xmm3, %xmm3
	vinserti128	$0, %xmm2, %ymm1, %ymm1
	vinserti128	$1, %xmm3, %ymm1, %ymm1

	/* Store sorted group back */
	vmovdqu	%ymm0, (%rsi)
	vmovdqu	%ymm1, 32(%rsi)

	/* Next group */
	addq	$64, %rsi
	subq	$8, %rdi
	jnz	.Lloop

.Lend:
	vzeroupper
	ret
	.size	sort8, .-sort8
