/*
 * sort8 - Sort each consecutive group of 8 long integers in place.
 * AVX2 implementation using a 19-comparator sorting network.
 *
 * Calling convention (System V AMD64 ABI):
 *   rdi = n (number of elements, multiple of 8)
 *   rsi = a (pointer to array of long)
 *
 * The function processes n/8 independent groups of 8 elements.
 * Each group is loaded into two YMM registers (4 elements each),
 * sorted with a vectorized sorting network, and stored back.
 */
#define _ASM_X86_UNWIND_H 1
#include <linux/asm.h>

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

	/* ===== Sort 4 elements within ymm0 (lanes 0..3) ===== */
	/* Stage 1: (0,1) and (2,3) - adjacent within 128-bit lanes */
	vpermq	$0x11, %ymm0, %ymm2		/* swap lanes 0<->1, 2<->3 */
	vpcmpgtq	%ymm2, %ymm0, %ymm3
	vpblendvpd	%ymm3, %ymm0, %ymm2, %ymm4	/* min */
	vpblendvpd	%ymm3, %ymm2, %ymm0, %ymm5	/* max */
	vblendpd	$0xA, %ymm5, %ymm4, %ymm0	/* 1010: min,max,min,max */

	/* Stage 2: (0,2) and (1,3) - cross 128-bit, same lane index */
	vperm2i128	$0x01, %ymm0, %ymm0, %ymm2	/* swap 128-bit halves */
	vpcmpgtq	%ymm2, %ymm0, %ymm3
	vpblendvpd	%ymm3, %ymm0, %ymm2, %ymm4
	vpblendvpd	%ymm3, %ymm2, %ymm0, %ymm5
	vblendpd	$0xC, %ymm4, %ymm5, %ymm0	/* 1100: min,min,max,max */

	/* Stage 3: (1,2) - adjacent across 128-bit boundary */
	vperm2i128	$0x01, %ymm0, %ymm0, %ymm2
	vpermq	$0x11, %ymm2, %ymm2		/* brings original lane2 to lane1 */
	vpcmpgtq	%ymm2, %ymm0, %ymm3
	vpblendvpd	%ymm3, %ymm0, %ymm2, %ymm4
	vpblendvpd	%ymm3, %ymm2, %ymm0, %ymm5
	vblendpd	$0x4, %ymm5, %ymm4, %ymm2	/* lane1=min, lane2=max */
	vblendpd	$0x6, %ymm0, %ymm2, %ymm0	/* 0110: keep 0,3; insert min,max at 1,2 */

	/* ===== Sort 4 elements within ymm1 (identical sequence) ===== */
	vpermq	$0x11, %ymm1, %ymm2
	vpcmpgtq	%ymm2, %ymm1, %ymm3
	vpblendvpd	%ymm3, %ymm1, %ymm2, %ymm4
	vpblendvpd	%ymm3, %ymm2, %ymm1, %ymm5
	vblendpd	$0xA, %ymm5, %ymm4, %ymm1

	vperm2i128	$0x01, %ymm1, %ymm1, %ymm2
	vpcmpgtq	%ymm2, %ymm1, %ymm3
	vpblendvpd	%ymm3, %ymm1, %ymm2, %ymm4
	vpblendvpd	%ymm3, %ymm2, %ymm1, %ymm5
	vblendpd	$0xC, %ymm4, %ymm5, %ymm1

	vperm2i128	$0x01, %ymm1, %ymm1, %ymm2
	vpermq	$0x11, %ymm2, %ymm2
	vpcmpgtq	%ymm2, %ymm1, %ymm3
	vpblendvpd	%ymm3, %ymm1, %ymm2, %ymm4
	vpblendvpd	%ymm3, %ymm2, %ymm1, %ymm5
	vblendpd	$0x4, %ymm5, %ymm4, %ymm2
	vblendpd	$0x6, %ymm1, %ymm2, %ymm1

	/* ===== Merge the two sorted halves (odd-even merge) ===== */
	/* Stage 4: (0,4),(1,5),(2,6),(3,7) - same lane cross */
	vpcmpgtq	%ymm1, %ymm0, %ymm2
	vpblendvpd	%ymm2, %ymm0, %ymm1, %ymm3	/* min */
	vpblendvpd	%ymm2, %ymm1, %ymm0, %ymm4	/* max */
	vmovdqa	%ymm3, %ymm0
	vmovdqa	%ymm4, %ymm1

	/* Stage 5: (2,4),(3,5) - A_high vs B_low */
	vperm2i128	$0x21, %ymm0, %ymm1, %ymm2	/* [A_high, B_low] */
	vperm2i128	$0x12, %ymm0, %ymm1, %ymm3	/* [B_low, A_high] */
	vpcmpgtq	%ymm3, %ymm2, %ymm4
	vpblendvpd	%ymm4, %ymm2, %ymm3, %ymm5	/* min */
	vpblendvpd	%ymm4, %ymm3, %ymm2, %ymm2	/* max */
	vperm2i128	$0x03, %ymm5, %ymm0, %ymm0	/* new A = [A_low, min_low] */
	vperm2i128	$0x12, %ymm1, %ymm2, %ymm1	/* new B = [max_low, B_high] */

	/* Stage 6: (1,2) in A, (5,6) in B, (3,4) cross */
	/* (1,2) in A */
	vperm2i128	$0x01, %ymm0, %ymm0, %ymm2
	vpermq	$0x11, %ymm2, %ymm2
	vpcmpgtq	%ymm2, %ymm0, %ymm3
	vpblendvpd	%ymm3, %ymm0, %ymm2, %ymm4
	vpblendvpd	%ymm3, %ymm2, %ymm0, %ymm5
	vblendpd	$0x4, %ymm5, %ymm4, %ymm2
	vblendpd	$0x6, %ymm0, %ymm2, %ymm0

	/* (5,6) in B (same as (1,2) in B) */
	vperm2i128	$0x01, %ymm1, %ymm1, %ymm2
	vpermq	$0x11, %ymm2, %ymm2
	vpcmpgtq	%ymm2, %ymm1, %ymm3
	vpblendvpd	%ymm3, %ymm1, %ymm2, %ymm4
	vpblendvpd	%ymm3, %ymm2, %ymm1, %ymm5
	vblendpd	$0x4, %ymm5, %ymm4, %ymm2
	vblendpd	$0x6, %ymm1, %ymm2, %ymm1

	/* (3,4) cross: A[3] vs B[0] - use 128-bit extracts for precision */
	vextracti128	$1, %ymm0, %xmm2		/* A_high = [a2,a3] */
	vextracti128	$0, %ymm1, %xmm3		/* B_low  = [b0,b1] */
	vpermq	$0x11, %xmm2, %xmm4		/* [a3,a2] */
	vpcmpgtq	%xmm3, %xmm4, %xmm5
	vpblendvpd	%xmm5, %xmm4, %xmm3, %xmm6	/* min in lane0 */
	vpblendvpd	%xmm5, %xmm3, %xmm4, %xmm4	/* max in lane0 */
	vpermq	$0x11, %xmm6, %xmm6		/* move min to lane1 */
	vblendpd	$0x2, %xmm2, %xmm6, %xmm2	/* A_high[1] = min */
	vblendpd	$0x1, %xmm3, %xmm4, %xmm3	/* B_low[0]  = max */
	vinserti128	$1, %xmm2, %ymm0, %ymm0
	vinserti128	$0, %xmm3, %ymm1, %ymm1

	/* Stage 7: (2,3) in A_high, (4,5) in B_low */
	/* A_high */
	vextracti128	$1, %ymm0, %xmm2
	vpermq	$0x11, %xmm2, %xmm3
	vpcmpgtq	%xmm3, %xmm2, %xmm4
	vpblendvpd	%xmm4, %xmm2, %xmm3, %xmm5	/* min */
	vpblendvpd	%xmm4, %xmm3, %xmm2, %xmm2	/* max */
	vblendpd	$0x1, %xmm5, %xmm2, %xmm2	/* [min,max] */
	vinserti128	$1, %xmm2, %ymm0, %ymm0

	/* B_low */
	vextracti128	$0, %ymm1, %xmm2
	vpermq	$0x11, %xmm2, %xmm3
	vpcmpgtq	%xmm3, %xmm2, %xmm4
	vpblendvpd	%xmm4, %xmm2, %xmm3, %xmm5
	vpblendvpd	%xmm4, %xmm3, %xmm2, %xmm2
	vblendpd	$0x1, %xmm5, %xmm2, %xmm2
	vinserti128	$0, %xmm2, %ymm1, %ymm1

	/* Stage 8: (3,4) final cross - A[3] vs B[0] */
	vextracti128	$1, %ymm0, %xmm2		/* A_high */
	vextracti128	$0, %ymm1, %xmm3		/* B_low */
	vpermq	$0x11, %xmm2, %xmm4		/* [a3,a2] */
	vpcmpgtq	%xmm3, %xmm4, %xmm5
	vpblendvpd	%xmm5, %xmm4, %xmm3, %xmm6	/* min */
	vpblendvpd	%xmm5, %xmm3, %xmm4, %xmm4	/* max */
	vpermq	$0x11, %xmm6, %xmm6		/* min to lane1 */
	vblendpd	$0x2, %xmm2, %xmm6, %xmm2
	vblendpd	$0x1, %xmm3, %xmm4, %xmm3
	vinserti128	$1, %xmm2, %ymm0, %ymm0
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
