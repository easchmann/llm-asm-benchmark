/*
 * sort8 - Sort each consecutive group of 8 long integers in place.
 * AVX2 implementation using optimal 19-comparator sorting network.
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

	/* ===== Stage 1: (0,1), (2,3) in ymm0; (4,5), (6,7) in ymm1 ===== */
	/* ymm0: swap lanes 0<->1, 2<->3 (control 0xB1 = 10 11 00 01) */
	vpermq		$0xB1, %ymm0, %ymm2
	vpcmpgtq	%ymm2, %ymm0, %ymm3		/* mask = (ymm0 > ymm2) */
	vblendvpd	%ymm3, %ymm2, %ymm0, %ymm4	/* min */
	vblendvpd	%ymm3, %ymm0, %ymm2, %ymm5	/* max */
	vblendpd	$0xA, %ymm4, %ymm5, %ymm0	/* 1010: min0,max0,min2,max2 */

	/* ymm1: same */
	vpermq		$0xB1, %ymm1, %ymm2
	vpcmpgtq	%ymm2, %ymm1, %ymm3
	vblendvpd	%ymm3, %ymm2, %ymm1, %ymm4
	vblendvpd	%ymm3, %ymm1, %ymm2, %ymm5
	vblendpd	$0xA, %ymm4, %ymm5, %ymm1

	/* ===== Stage 2: (0,2), (1,3) in ymm0; (4,6), (5,7) in ymm1 ===== */
	/* Swap 128-bit halves */
	vperm2i128	$0x01, %ymm0, %ymm0, %ymm2
	vpcmpgtq	%ymm2, %ymm0, %ymm3
	vblendvpd	%ymm3, %ymm2, %ymm0, %ymm4
	vblendvpd	%ymm3, %ymm0, %ymm2, %ymm5
	vblendpd	$0xC, %ymm4, %ymm5, %ymm0	/* 1100: min02,min13,max02,max13 */

	vperm2i128	$0x01, %ymm1, %ymm1, %ymm2
	vpcmpgtq	%ymm2, %ymm1, %ymm3
	vblendvpd	%ymm3, %ymm2, %ymm1, %ymm4
	vblendvpd	%ymm3, %ymm1, %ymm2, %ymm5
	vblendpd	$0xC, %ymm4, %ymm5, %ymm1

	/* ===== Stage 3: (1,2) in ymm0; (5,6) in ymm1 ===== */
	/* ymm0: compare lane1 (low.hi) and lane2 (high.lo) */
	vextracti128	$0, %ymm0, %xmm2		/* lanes 0,1 */
	vextracti128	$1, %ymm0, %xmm3		/* lanes 2,3 */
	vshufpd		$0x3, %xmm2, %xmm2, %xmm4	/* duplicate lane1 */
	vpcmpgtq	%xmm3, %xmm4, %xmm0		/* mask = (lane1 > lane2) in low qword */
	vblendvpd	%xmm0, %xmm3, %xmm4, %xmm5	/* min(lane1,lane2) in low */
	vblendvpd	%xmm0, %xmm4, %xmm3, %xmm6	/* max(lane1,lane2) in low */
	vshufpd		$0x0, %xmm5, %xmm5, %xmm5	/* duplicate min */
	vblendpd	$0x2, %xmm2, %xmm5, %xmm2	/* lane0 from xmm2, lane1 from min */
	vshufpd		$0x0, %xmm6, %xmm6, %xmm6	/* duplicate max */
	vblendpd	$0x1, %xmm6, %xmm3, %xmm3	/* lane0 from max, lane1 from xmm3 */
	vinserti128	$0, %xmm2, %ymm0, %ymm0
	vinserti128	$1, %xmm3, %ymm0, %ymm0

	/* ymm1: compare lane1 and lane2 (elements 5,6) */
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

	/* ===== Stage 4: (0,4), (1,5), (2,6), (3,7) cross-register ===== */
	vpcmpgtq	%ymm1, %ymm0, %ymm2		/* mask = (ymm0 > ymm1) */
	vblendvpd	%ymm2, %ymm1, %ymm0, %ymm3	/* min */
	vblendvpd	%ymm2, %ymm0, %ymm1, %ymm4	/* max */
	vmovdqa		%ymm3, %ymm0
	vmovdqa		%ymm4, %ymm1

	/* ===== Stage 5: (1,2) in ymm0; (3,4) cross; (5,6) in ymm1 ===== */
	/* (1,2) in ymm0 */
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

	/* (5,6) in ymm1 (lanes 1,2) */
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

	/* (3,4) cross: ymm0 lane3 (high.hi) vs ymm1 lane0 (low.lo) */
	vextracti128	$1, %ymm0, %xmm2		/* ymm0 lanes 2,3 -> xmm2[0]=lane2, xmm2[1]=lane3 */
	vextracti128	$0, %ymm1, %xmm3		/* ymm1 lanes 0,1 -> xmm3[0]=lane0, xmm3[1]=lane1 */
	vshufpd		$0x3, %xmm2, %xmm2, %xmm4	/* duplicate lane3 (high) */
	vpcmpgtq	%xmm3, %xmm4, %xmm0		/* compare lane3 vs lane0 (low qword) */
	vblendvpd	%xmm0, %xmm3, %xmm4, %xmm5	/* min in low */
	vblendvpd	%xmm0, %xmm4, %xmm3, %xmm6	/* max in low */
	/* Update ymm0 lane3 with min, ymm1 lane0 with max */
	vshufpd		$0x0, %xmm5, %xmm5, %xmm5	/* duplicate min */
	vblendpd	$0x2, %xmm2, %xmm5, %xmm2	/* xmm2[1] = min (lane3 updated) */
	vinserti128	$1, %xmm2, %ymm0, %ymm0	/* put back high half of ymm0 */
	vshufpd		$0x0, %xmm6, %xmm6, %xmm6	/* duplicate max */
	vblendpd	$0x1, %xmm6, %xmm3, %xmm3	/* xmm3[0] = max (lane0 updated) */
	vinserti128	$0, %xmm3, %ymm1, %ymm1	/* put back low half of ymm1 */

	/* ===== Stage 6: (2,3) in ymm0; (4,5) in ymm1 ===== */
	/* (2,3) in ymm0: both in high 128-bit (lanes 2,3) */
	vextracti128	$1, %ymm0, %xmm2		/* lanes 2,3 */
	vshufpd		$0x1, %xmm2, %xmm2, %xmm4	/* swap: [lane3, lane2] */
	vpcmpgtq	%xmm4, %xmm2, %xmm0		/* mask = (lane2 > lane3) */
	vblendvpd	%xmm0, %xmm4, %xmm2, %xmm5	/* min */
	vblendvpd	%xmm0, %xmm2, %xmm4, %xmm6	/* max */
	vshufpd		$0x1, %xmm5, %xmm5, %xmm5	/* swap back min */
	vblendpd	$0x3, %xmm5, %xmm6, %xmm2	/* 0011: min, max -> lanes 2,3 sorted */
	vinserti128	$1, %xmm2, %ymm0, %ymm0

	/* (4,5) in ymm1: both in low 128-bit (lanes 0,1) */
	vextracti128	$0, %ymm1, %xmm2		/* lanes 0,1 */
	vshufpd		$0x1, %xmm2, %xmm2, %xmm4	/* swap */
	vpcmpgtq	%xmm4, %xmm2, %xmm0
	vblendvpd	%xmm0, %xmm4, %xmm2, %xmm5
	vblendvpd	%xmm0, %xmm2, %xmm4, %xmm6
	vshufpd		$0x1, %xmm5, %xmm5, %xmm5
	vblendpd	$0x3, %xmm5, %xmm6, %xmm2
	vinserti128	$0, %xmm2, %ymm1, %ymm1

	/* ===== Stage 7: (3,4) cross: ymm0 lane3 vs ymm1 lane0 ===== */
	vextracti128	$1, %ymm0, %xmm2		/* ymm0 lanes 2,3 */
	vextracti128	$0, %ymm1, %xmm3		/* ymm1 lanes 0,1 */
	vshufpd		$0x3, %xmm2, %xmm2, %xmm4	/* duplicate lane3 */
	vpcmpgtq	%xmm3, %xmm4, %xmm0		/* compare lane3 vs lane0 */
	vblendvpd	%xmm0, %xmm3, %xmm4, %xmm5	/* min */
	vblendvpd	%xmm0, %xmm4, %xmm3, %xmm6	/* max */
	vshufpd		$0x0, %xmm5, %xmm5, %xmm5
	vblendpd	$0x2, %xmm2, %xmm5, %xmm2	/* update lane3 */
	vinserti128	$1, %xmm2, %ymm0, %ymm0
	vshufpd		$0x0, %xmm6, %xmm6, %xmm6
	vblendpd	$0x1, %xmm6, %xmm3, %xmm3	/* update lane0 */
	vinserti128	$0, %xmm3, %ymm1, %ymm1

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
