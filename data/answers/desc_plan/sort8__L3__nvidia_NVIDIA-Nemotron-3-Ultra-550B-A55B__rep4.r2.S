/*
 * sort8 - Sort each consecutive group of 8 long integers in place.
 * AVX2 implementation using a sorting network.
 *
 * Calling convention (System V AMD64 ABI):
 *   rdi = n (number of elements, multiple of 8)
 *   rsi = a (pointer to array of long)
 *
 * The function processes n/8 independent groups of 8 elements.
 * Each group is loaded into two YMM registers (4 elements each),
 * sorted with a vectorized sorting network, and stored back.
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
	/* Stage 1: (0,1) and (2,3) - adjacent within 128-bit lanes */
	vpermq	$0x11, %ymm1, %ymm3		/* swap lanes 0<->1, 2<->3 */
	vpcmpgtq	%ymm1, %ymm3, %ymm0
	vpblendvpd	%ymm1, %ymm3, %ymm4		/* min */
	vpblendvpd	%ymm3, %ymm1, %ymm5		/* max */
	vblendpd	$0xA, %ymm5, %ymm4, %ymm1	/* 1010: min,max,min,max */

	/* Stage 2: (0,2) and (1,3) - cross 128-bit, same lane index */
	vperm2i128	$0x01, %ymm1, %ymm1, %ymm3	/* swap 128-bit halves */
	vpcmpgtq	%ymm1, %ymm3, %ymm0
	vpblendvpd	%ymm1, %ymm3, %ymm4
	vpblendvpd	%ymm3, %ymm1, %ymm5
	vblendpd	$0xC, %ymm5, %ymm4, %ymm1	/* 1100: min,min,max,max */

	/* Stage 3: (1,2) - adjacent across 128-bit boundary */
	vextracti128	$0, %ymm1, %xmm3		/* low half = lanes 0,1 */
	vextracti128	$1, %ymm1, %xmm4		/* high half = lanes 2,3 */
	vshufpd	$0x3, %xmm3, %xmm3, %xmm5	/* xmm5 = [lane1, lane1] */
	vpcmpgtq	%xmm5, %xmm4, %xmm0
	vpblendvpd	%xmm5, %xmm4, %xmm6		/* min */
	vpblendvpd	%xmm4, %xmm5, %xmm7		/* max */
	vblendpd	$0x2, %xmm6, %xmm3, %xmm3	/* lane1 = min */
	vblendpd	$0x1, %xmm7, %xmm4, %xmm4	/* lane0 = max */
	vinserti128	$0, %xmm3, %ymm1, %ymm1
	vinserti128	$1, %xmm4, %ymm1, %ymm1

	/* ===== Sort 4 elements within ymm2 (identical sequence) ===== */
	vpermq	$0x11, %ymm2, %ymm3
	vpcmpgtq	%ymm2, %ymm3, %ymm0
	vpblendvpd	%ymm2, %ymm3, %ymm4
	vpblendvpd	%ymm3, %ymm2, %ymm5
	vblendpd	$0xA, %ymm5, %ymm4, %ymm2

	vperm2i128	$0x01, %ymm2, %ymm2, %ymm3
	vpcmpgtq	%ymm2, %ymm3, %ymm0
	vpblendvpd	%ymm2, %ymm3, %ymm4
	vpblendvpd	%ymm3, %ymm2, %ymm5
	vblendpd	$0xC, %ymm5, %ymm4, %ymm2

	vextracti128	$0, %ymm2, %xmm3
	vextracti128	$1, %ymm2, %xmm4
	vshufpd	$0x3, %xmm3, %xmm3, %xmm5
	vpcmpgtq	%xmm5, %xmm4, %xmm0
	vpblendvpd	%xmm5, %xmm4, %xmm6
	vpblendvpd	%xmm4, %xmm5, %xmm7
	vblendpd	$0x2, %xmm6, %xmm3, %xmm3
	vblendpd	$0x1, %xmm7, %xmm4, %xmm4
	vinserti128	$0, %xmm3, %ymm2, %ymm2
	vinserti128	$1, %xmm4, %ymm2, %ymm2

	/* ===== Merge the two sorted halves (odd-even merge) ===== */
	/* Stage 4: (0,4),(1,5),(2,6),(3,7) - same lane cross */
	vpcmpgtq	%ymm2, %ymm1, %ymm0
	vpblendvpd	%ymm1, %ymm2, %ymm3		/* min */
	vpblendvpd	%ymm2, %ymm1, %ymm4		/* max */
	vmovdqa	%ymm3, %ymm1
	vmovdqa	%ymm4, %ymm2

	/* Stage 5: (2,4),(3,5) - A_high vs B_low */
	vperm2i128	$0x21, %ymm1, %ymm2, %ymm3	/* [A_high, B_low] */
	vperm2i128	$0x12, %ymm1, %ymm2, %ymm4	/* [B_low, A_high] */
	vpcmpgtq	%ymm3, %ymm4, %ymm0
	vpblendvpd	%ymm3, %ymm4, %ymm5		/* min */
	vpblendvpd	%ymm4, %ymm3, %ymm6		/* max */
	vperm2i128	$0x20, %ymm1, %ymm5, %ymm1	/* new A = [A_low, min_low] */
	vperm2i128	$0x12, %ymm2, %ymm6, %ymm2	/* new B = [max_low, B_high] */

	/* Stage 6: (1,2) in A, (5,6) in B, (3,4) cross */
	/* (1,2) in A */
	vextracti128	$0, %ymm1, %xmm3
	vextracti128	$1, %ymm1, %xmm4
	vshufpd	$0x3, %xmm3, %xmm3, %xmm5
	vpcmpgtq	%xmm5, %xmm4, %xmm0
	vpblendvpd	%xmm5, %xmm4, %xmm6
	vpblendvpd	%xmm4, %xmm5, %xmm7
	vblendpd	$0x2, %xmm6, %xmm3, %xmm3
	vblendpd	$0x1, %xmm7, %xmm4, %xmm4
	vinserti128	$0, %xmm3, %ymm1, %ymm1
	vinserti128	$1, %xmm4, %ymm1, %ymm1

	/* (5,6) in B */
	vextracti128	$0, %ymm2, %xmm3
	vextracti128	$1, %ymm2, %xmm4
	vshufpd	$0x3, %xmm3, %xmm3, %xmm5
	vpcmpgtq	%xmm5, %xmm4, %xmm0
	vpblendvpd	%xmm5, %xmm4, %xmm6
	vpblendvpd	%xmm4, %xmm5, %xmm7
	vblendpd	$0x2, %xmm6, %xmm3, %xmm3
	vblendpd	$0x1, %xmm7, %xmm4, %xmm4
	vinserti128	$0, %xmm3, %ymm2, %ymm2
	vinserti128	$1, %xmm4, %ymm2, %ymm2

	/* (3,4) cross: A[3] vs B[0] */
	vextracti128	$1, %ymm1, %xmm3		/* A_high */
	vextracti128	$0, %ymm2, %xmm4		/* B_low */
	vshufpd	$0x3, %xmm3, %xmm3, %xmm5	/* [a3,a3] */
	vpcmpgtq	%xmm5, %xmm4, %xmm0
	vpblendvpd	%xmm5, %xmm4, %xmm6		/* min */
	vpblendvpd	%xmm4, %xmm5, %xmm7		/* max */
	vblendpd	$0x2, %xmm6, %xmm3, %xmm3	/* A_high[1] = min */
	vblendpd	$0x1, %xmm7, %xmm4, %xmm4	/* B_low[0]  = max */
	vinserti128	$1, %xmm3, %ymm1, %ymm1
	vinserti128	$0, %xmm4, %ymm2, %ymm2

	/* Stage 7: (2,3) in A_high, (4,5) in B_low */
	/* A_high */
	vextracti128	$1, %ymm1, %xmm3
	vshufpd	$0x1, %xmm3, %xmm3, %xmm4	/* swap lanes */
	vpcmpgtq	%xmm3, %xmm4, %xmm0
	vpblendvpd	%xmm3, %xmm4, %xmm5		/* min */
	vpblendvpd	%xmm4, %xmm3, %xmm6		/* max */
	vblendpd	$0x2, %xmm6, %xmm5, %xmm3	/* [min,max] */
	vinserti128	$1, %xmm3, %ymm1, %ymm1

	/* B_low */
	vextracti128	$0, %ymm2, %xmm3
	vshufpd	$0x1, %xmm3, %xmm3, %xmm4
	vpcmpgtq	%xmm3, %xmm4, %xmm0
	vpblendvpd	%xmm3, %xmm4, %xmm5
	vpblendvpd	%xmm4, %xmm3, %xmm6
	vblendpd	$0x2, %xmm6, %xmm5, %xmm3
	vinserti128	$0, %xmm3, %ymm2, %ymm2

	/* Stage 8: (3,4) final cross - A[3] vs B[0] */
	vextracti128	$1, %ymm1, %xmm3		/* A_high */
	vextracti128	$0, %ymm2, %xmm4		/* B_low */
	vshufpd	$0x3, %xmm3, %xmm3, %xmm5	/* [a3,a3] */
	vpcmpgtq	%xmm5, %xmm4, %xmm0
	vpblendvpd	%xmm5, %xmm4, %xmm6		/* min */
	vpblendvpd	%xmm4, %xmm5, %xmm7		/* max */
	vblendpd	$0x2, %xmm6, %xmm3, %xmm3
	vblendpd	$0x1, %xmm7, %xmm4, %xmm4
	vinserti128	$1, %xmm3, %ymm1, %ymm1
	vinserti128	$0, %xmm4, %ymm2, %ymm2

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
