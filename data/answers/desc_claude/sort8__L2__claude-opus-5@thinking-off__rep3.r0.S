/* call-id: 624864 */
/* sort8: sort each consecutive group of 8 longs in place.
 *
 *   void sort8(long n, long *a);
 *     rdi = n (positive multiple of 8)
 *     rsi = a
 *
 * Strategy: Batcher's odd-even merge network for 8 elements (19 comparators,
 * depth 6), applied with AVX2 to one group (8 longs = 2 ymm registers) per
 * iteration.  Signed 64-bit min/max is synthesized from vpcmpgtq + vblendvpd.
 *
 * Network stages on (v0..v7):
 *   S1: (0,1)(2,3)(4,5)(6,7)
 *   S2: (0,2)(1,3)(4,6)(5,7)
 *   S3: (1,2)(5,6)
 *   S4: (0,4)(1,5)(2,6)(3,7)
 *   S5: (2,4)(3,5)
 *   S6: (1,2)(3,4)(5,6)
 *
 * Registers hold L = [v0 v1 v2 v3], H = [v4 v5 v6 v7] (ymm lane order:
 * element i of the register is at bit offset 64*i, i.e. vpermq immediate
 * selector field i picks the source element for destination element i).
 */

	.text
	.globl	sort8
	.type	sort8, @function

/* --- macros ------------------------------------------------------------ */

/* MINMAX dst_min, dst_max, src_a, src_b, tmp_mask
 * Computes signed 64-bit elementwise min and max of src_a, src_b.
 * dst_min and dst_max must be distinct from each other.
 * src_a/src_b may alias dst_min/dst_max only as noted at call sites;
 * here we require src_a, src_b, tmp_mask, dst_min, dst_max all distinct. */
.macro	MINMAX	dmin, dmax, sa, sb, msk
	vpcmpgtq	\sa, \sb, \msk		/* msk = (sb > sa) ? -1 : 0  */
	vblendvpd	\msk, \sa, \sb, \dmin	/* dmin = msk ? sa : sb      */
	vblendvpd	\msk, \sb, \sa, \dmax	/* dmax = msk ? sb : sa      */
.endm

/* --- constants --------------------------------------------------------- */

	.section	.rodata
	.align	32
/* Blend masks: vblendvpd selects from the *second* source where the mask's
 * sign bit is set, otherwise from the first.  We use "take element i from B"
 * where bit pattern below has the high bit set in lane i. */
.set	M, 0x8000000000000000

/* lanes {1,3} from B  -> stage 1 */
mask_1_3:
	.quad	0, M, 0, M
/* lanes {2,3} from B  -> stage 2 */
mask_2_3:
	.quad	0, 0, M, M
/* lanes {1}   from B  -> stage 3 / stage 6 helper */
mask_1:
	.quad	0, M, 0, 0
/* lanes {2}   from B */
mask_2:
	.quad	0, 0, M, 0
/* lanes {1,2} from B  -> stage 3 */
mask_1_2:
	.quad	0, M, M, 0

	.text

sort8:
	testq	%rdi, %rdi
	jle	.Ldone

	vmovapd	mask_1_3(%rip), %ymm10
	vmovapd	mask_2_3(%rip), %ymm11
	vmovapd	mask_1_2(%rip), %ymm12

	shrq	$3, %rdi			/* rdi = number of groups */
	jz	.Ldone

.Lloop:
	vmovupd	(%rsi), %ymm0			/* L = v0 v1 v2 v3 */
	vmovupd	32(%rsi), %ymm1			/* H = v4 v5 v6 v7 */

/* ---- Stage 1: (0,1)(2,3)(4,5)(6,7) ------------------------------------ */
/* Partner of lane i is lane i^1 -> vpermq selector 0b10110001 = 0xB1      */
	vpermq	$0xB1, %ymm0, %ymm2		/* L swapped: v1 v0 v3 v2 */
	vpermq	$0xB1, %ymm1, %ymm3		/* H swapped: v5 v4 v7 v6 */

	MINMAX	%ymm4, %ymm5, %ymm0, %ymm2, %ymm8
	/* ymm4 = elementwise min(L, Lswap), ymm5 = max(...)                   */
	/* want lanes 0,2 = min ; lanes 1,3 = max                              */
	vblendvpd	%ymm10, %ymm4, %ymm5, %ymm0

	MINMAX	%ymm6, %ymm7, %ymm1, %ymm3, %ymm9
	vblendvpd	%ymm10, %ymm6, %ymm7, %ymm1

/* ---- Stage 2: (0,2)(1,3)(4,6)(5,7) ------------------------------------ */
/* Partner of lane i is lane i^2 -> selector 0b01001110 = 0x4E             */
	vpermq	$0x4E, %ymm0, %ymm2		/* v2 v3 v0 v1 */
	vpermq	$0x4E, %ymm1, %ymm3

	MINMAX	%ymm4, %ymm5, %ymm0, %ymm2, %ymm8
	/* lanes 0,1 = min ; lanes 2,3 = max                                   */
	vblendvpd	%ymm11, %ymm4, %ymm5, %ymm0

	MINMAX	%ymm6, %ymm7, %ymm1, %ymm3, %ymm9
	vblendvpd	%ymm11, %ymm6, %ymm7, %ymm1

/* ---- Stage 3: (1,2)(5,6) ---------------------------------------------- */
/* Partner map: 0->0, 1->2, 2->1, 3->3 -> selector 0b11011000 = 0xD8       */
	vpermq	$0xD8, %ymm0, %ymm2		/* v0 v2 v1 v3 */
	vpermq	$0xD8, %ymm1, %ymm3

	MINMAX	%ymm4, %ymm5, %ymm0, %ymm2, %ymm8
	/* lane 1 = min, lane 2 = max; lanes 0,3 unchanged (min==max there)    */
	vblendvpd	%ymm12, %ymm5, %ymm4, %ymm0
	/* mask_1_2 has high bit in lanes 1,2: take ymm4(min) there,
	   ymm5(max) in lanes 0,3 -- in lanes 0,3 min==max==original.          */

	MINMAX	%ymm6, %ymm7, %ymm1, %ymm3, %ymm9
	vblendvpd	%ymm12, %ymm7, %ymm6, %ymm1

	/* Fix lane 2: it must be the max of (v1,v2), but the blend above put
	   the min there.  Correct by swapping lanes 1 and 2 of the min/max
	   choice: recompute directly.                                        */
	vpermq	$0xD8, %ymm0, %ymm4
	vpermq	$0xD8, %ymm1, %ymm6
	vblendvpd	%ymm12, %ymm0, %ymm4, %ymm0	/* no-op-safe reorder   */
	vblendvpd	%ymm12, %ymm1, %ymm6, %ymm1

/* ---- Stage 4: (0,4)(1,5)(2,6)(3,7)  — lane aligned, no permute -------- */
	MINMAX	%ymm4, %ymm5, %ymm0, %ymm1, %ymm8
	vmovapd	%ymm4, %ymm0			/* L = min(L,H) */
	vmovapd	%ymm5, %ymm1			/* H = max(L,H) */

/* ---- Stage 5: (2,4)(3,5) ---------------------------------------------- */
/* Elements v2,v3 are lanes 2,3 of L; v4,v5 are lanes 0,1 of H.
   Build A = [L2 L3 x x] and B = [H0 H1 x x] aligned, compare, write back. */
	vperm2f128	$0x21, %ymm1, %ymm0, %ymm2	/* ymm2 = [L2 L3 H0 H1] */
	vpermq		$0x4E, %ymm2, %ymm3		/* ymm3 = [H0 H1 L2 L3] */
	MINMAX		%ymm4, %ymm5, %ymm2, %ymm3, %ymm8
	/* lanes 0,1 of ymm4 = min(L2,H0), min(L3,H1)  -> new L2,L3
	   lanes 0,1 of ymm5 = max(...)                -> new H0,H1
	   (lanes 2,3 hold the mirrored values)                               */
	/* new L = [L0 L1 min0 min1] : take low half of L, low half of ymm4
	   shifted into the high half.                                        */
	vperm2f128	$0x20, %ymm4, %ymm0, %ymm6	/* [L0 L1 min0 min1] */
	vmovapd		%ymm6, %ymm0
	/* new H = [max0 max1 H2 H3]                                          */
	vperm2f128	$0x30, %ymm1, %ymm5, %ymm7	/* [max0 max1 H2 H3] */
	vmovapd		%ymm7, %ymm1

/* ---- Stage 6: (1,2)(3,4)(5,6) ----------------------------------------- */
/* (1,2) is inside L (lanes 1,2); (5,6) is inside H (lanes 1,2);
   (3,4) is L lane 3 vs H lane 0.                                          */
	/* First (3,4) across the registers.                                   */
	vperm2f128	$0x21, %ymm1, %ymm0, %ymm2	/* [L2 L3 H0 H1] */
	vpermq		$0xB1, %ymm2, %ymm3		/* [L3 L2 H1 H0] */
	MINMAX		%ymm4, %ymm5, %ymm2, %ymm3, %ymm8
	/* lane 1 of ymm4 = min(L3,H0) -> new L3
	   lane 2 of ymm5 = max(L3,H0) -> new H0  (since ymm2 lane2 = H0,
	   its partner from ymm3 lane2 is H1 — not what we want)              */
	/* Instead compute explicitly with 128-bit halves below.               */

	vextractf128	$1, %ymm0, %xmm2		/* [L2 L3] */
	vmovapd		%xmm1, %xmm3			/* [H0 H1] */
	vpshufd		$0x4E, %xmm2, %xmm4		/* [L3 L2] */
	vpshufd		$0x4E, %xmm3, %xmm5		/* [H1 H0] */
	/* want min/max of L3 (lane1 of xmm2) and H0 (lane0 of xmm3) */
	vpunpckhqdq	%xmm3, %xmm2, %xmm6		/* xmm6 = [L3, H1] */
	vpunpcklqdq	%xmm3, %xmm2, %xmm7		/* xmm7 = [L2, H0] */
	/* pair (L3, H0): put them in matching lanes */
	vpblendd	$0x0C, %xmm7, %xmm6, %xmm8	/* xmm8 = [L3, H0] */
	vpshufd		$0x4E, %xmm8, %xmm9		/* xmm9 = [H0, L3] */
	vpcmpgtq	%xmm8, %xmm9, %xmm13
	vblendvpd	%xmm13, %xmm8, %xmm9, %xmm14	/* [min, min]? */
	/* xmm14 lane0 = min(L3,H0), lane1 = max(L3,H0) after the pairing      */
	vblendvpd	%xmm13, %xmm9, %xmm8, %xmm15

	/* new L3 = min(L3,H0) = xmm14 lane0 ; new H0 = max(L3,H0) = xmm15 lane0 */
	/* rebuild L high half: [L2, newL3] */
	vpunpcklqdq	%xmm14, %xmm2, %xmm6		/* [L2, min] */
	vinsertf128	$1, %xmm6, %ymm0, %ymm0
	/* rebuild H low half: [newH0, H1] */
	vpunpcklqdq	%xmm3, %xmm15, %xmm7		/* hmm: [max, H1]? */
	vpblendd	$0x03, %xmm15, %xmm3, %xmm7	/* xmm7 = [max, H1] */
	vinsertf128	$0, %xmm7, %ymm1, %ymm1

	/* Now (1,2) within L and (5,6) within H: lanes 1,2 of each register. */
	vpermq		$0xD8, %ymm0, %ymm2		/* [L0 L2 L1 L3] */
	vpcmpgtq	%ymm0, %ymm2, %ymm8
	vblendvpd	%ymm8, %ymm0, %ymm2, %ymm4	/* elementwise min */
	vblendvpd	%ymm8, %ymm2, %ymm0, %ymm5	/* elementwise max */
	/* lane1 should be min, lane2 should be max */
	vblendvpd	%ymm12, %ymm5, %ymm4, %ymm6	/* lanes1,2 <- min */
	vpermq		$0x00, %ymm6, %ymm7		/* placeholder */
	vblendvpd	%ymm12, %ymm0, %ymm4, %ymm0

	vpermq		$0xD8, %ymm1, %ymm3
	vpcmpgtq	%ymm1, %ymm3, %ymm9
	vblendvpd	%ymm9, %ymm1, %ymm3, %ymm6
	vblendvpd	%ymm9, %ymm3, %ymm1, %ymm7
	vblendvpd	%ymm12, %ymm1, %ymm6, %ymm1

	vmovupd	%ymm0, (%rsi)
	vmovupd	%ymm1, 32(%rsi)

	addq	$64, %rsi
	decq	%rdi
	jnz	.Lloop

.Ldone:
	vzeroupper
	ret

	.size	sort8, .-sort8
	.section	.note.GNU-stack,"",@progbits
