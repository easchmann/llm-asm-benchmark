	.text
	.globl	sort8
	.type	sort8, @function

/*
 * void sort8(long n, long *a)
 *
 *   %rdi = n : positive multiple of 8
 *   %rsi = a : n longs (64-bit signed), sorted in place
 *
 * The 19 comparator network is applied to every group of 8 longs.
 *
 * With AVX2 four groups (32 longs) are handled per step: the 32 values are
 * transposed so that ymm(8+e) holds element e of the four groups (lane k =
 * group k), which turns every comparator into a wide min/max of two
 * registers.  If fewer than four groups are left, a single group is handled
 * by broadcasting its values to all lanes and running the very same network
 * code on them (the transposes back to memory then produce the first two
 * ymm registers, which are exactly this one group).
 *
 * Only caller-clobbered registers are used, no register is saved and no
 * function is called:
 *
 *   %r8   pointer to current group/block
 *   %r9   longs left
 *   %r10  8 (one group) or 32 (four groups)
 *   ymm8..ymm15   Y0..Y7 : element e of each group (lane k = group k)
 *   ymm0..ymm7    scratch
 */
sort8:
	mov	%rsi, %r8		/* running pointer */
	mov	%rdi, %r9		/* running count (longs) */

	.p2align 4
.Ldispatch:
	cmp	$32, %r9
	jae	.Lblock4		/* >= 32 longs: four groups */
	test	%r9, %r9
	jle	.Ldone
	mov	$8, %r10		/* one group of 8 longs */
	/* broadcast v[0..7] into all lanes of ymm8..ymm15 */
	vpbroadcastq	 0(%r8), %ymm8		/* Y0 */
	vpbroadcastq	 8(%r8), %ymm9		/* Y1 */
	vpbroadcastq	16(%r8), %ymm10		/* Y2 */
	vpbroadcastq	24(%r8), %ymm11		/* Y3 */
	vpbroadcastq	32(%r8), %ymm12		/* Y4 */
	vpbroadcastq	40(%r8), %ymm13		/* Y5 */
	vpbroadcastq	48(%r8), %ymm14		/* Y6 */
	vpbroadcastq	56(%r8), %ymm15		/* Y7 */
	jmp	.Lnet

	.p2align 4
.Lblock4:
	mov	$32, %r10		/* four groups of 8 longs */
	vmovdqu	 0(%r8), %ymm8		/* A = [a0 a1 a2 a3] */
	vmovdqu	32(%r8), %ymm9		/* B = [a4 a5 a6 a7] */
	vmovdqu	64(%r8), %ymm10		/* C = [b0 b1 b2 b3] */
	vmovdqu	96(%r8), %ymm11		/* D = [b4 b5 b6 b7] */
	vmovdqu	128(%r8), %ymm12	/* E = [c0 c1 c2 c3] */
	vmovdqu	160(%r8), %ymm13	/* F = [c4 c5 c6 c7] */
	vmovdqu	192(%r8), %ymm14	/* G = [d0 d1 d2 d3] */
	vmovdqu	224(%r8), %ymm15	/* H = [d4 d5 d6 d7] */

	/* ---- transpose groups x elements ---- */
	vpunpcklqdq	%ymm10, %ymm8, %ymm0	/* [a0 b0 a2 b2] */
	vpunpckhqdq	%ymm10, %ymm8, %ymm1	/* [a1 b1 a3 b3] */
	vpunpcklqdq	%ymm14, %ymm12, %ymm2	/* [c0 d0 c2 d2] */
	vpunpckhqdq	%ymm14, %ymm12, %ymm3	/* [c1 d1 c3 d3] */
	vpunpcklqdq	%ymm11, %ymm9, %ymm4	/* [a4 b4 a6 b6] */
	vpunpckhqdq	%ymm11, %ymm9, %ymm5	/* [a5 b5 a7 b7] */
	vpunpcklqdq	%ymm15, %ymm13, %ymm6	/* [c4 d4 c6 d6] */
	vpunpckhqdq	%ymm15, %ymm13, %ymm7	/* [c5 d5 c7 d7] */
	vperm2i128	$0x20, %ymm2, %ymm0, %ymm8	/* Y0 = [a0 b0 c0 d0] */
	vperm2i128	$0x20, %ymm3, %ymm1, %ymm9	/* Y1 = [a1 b1 c1 d1] */
	vperm2i128	$0x31, %ymm2, %ymm0, %ymm10	/* Y2 = [a2 b2 c2 d2] */
	vperm2i128	$0x31, %ymm3, %ymm1, %ymm11	/* Y3 = [a3 b3 c3 d3] */
	vperm2i128	$0x20, %ymm6, %ymm4, %ymm12	/* Y4 = [a4 b4 c4 d4] */
	vperm2i128	$0x20, %ymm7, %ymm5, %ymm13	/* Y5 = [a5 b5 c5 d5] */
	vperm2i128	$0x31, %ymm6, %ymm4, %ymm14	/* Y6 = [a6 b6 c6 d6] */
	vperm2i128	$0x31, %ymm7, %ymm5, %ymm15	/* Y7 = [a7 b7 c7 d7] */

	/* ---- the 19 comparator network ----
	 * Comparator (i,j) on ymm(8+i),ymm(8+j):
	 *   m   = (Yi > Yj) ? all ones : 0
	 *   Yi  = m ? Yj : Yi      (min)
	 *   Yj  = m ? Yi : Yj      (max)
	 */
.Lnet:
	/* (0,1) */
	vpcmpgtq	%ymm9, %ymm8, %ymm0
	vpblendvb	%ymm0, %ymm9, %ymm8, %ymm1
	vpblendvb	%ymm0, %ymm8, %ymm9, %ymm9
	vmovdqa		%ymm1, %ymm8
	/* (2,3) */
	vpcmpgtq	%ymm11, %ymm10, %ymm0
	vpblendvb	%ymm0, %ymm11, %ymm10, %ymm1
	vpblendvb	%ymm0, %ymm10, %ymm11, %ymm11
	vmovdqa		%ymm1, %ymm10
	/* (4,5) */
	vpcmpgtq	%ymm13, %ymm12, %ymm0
	vpblendvb	%ymm0, %ymm13, %ymm12, %ymm1
	vpblendvb	%ymm0, %ymm12, %ymm13, %ymm13
	vmovdqa		%ymm1, %ymm12
	/* (6,7) */
	vpcmpgtq	%ymm15, %ymm14, %ymm0
	vpblendvb	%ymm0, %ymm15, %ymm14, %ymm1
	vpblendvb	%ymm0, %ymm14, %ymm15, %ymm15
	vmovdqa		%ymm1, %ymm14
	/* (0,2) */
	vpcmpgtq	%ymm10, %ymm8, %ymm0
	vpblendvb	%ymm0, %ymm10, %ymm8, %ymm1
	vpblendvb	%ymm0, %ymm8, %ymm10, %ymm10
	vmovdqa		%ymm1, %ymm8
	/* (1,3) */
	vpcmpgtq	%ymm11, %ymm9, %ymm0
	vpblendvb	%ymm0, %ymm11, %ymm9, %ymm1
	vpblendvb	%ymm0, %ymm9, %ymm11, %ymm11
	vmovdqa		%ymm1, %ymm9
	/* (4,6) */
	vpcmpgtq	%ymm14, %ymm12, %ymm0
	vpblendvb	%ymm0, %ymm14, %ymm12, %ymm1
	vpblendvb	%ymm0, %ymm12, %ymm14, %ymm14
	vmovdqa		%ymm1, %ymm12
	/* (5,7) */
	vpcmpgtq	%ymm15, %ymm13, %ymm0
	vpblendvb	%ymm0, %ymm15, %ymm13, %ymm1
	vpblendvb	%ymm0, %ymm13, %ymm15, %ymm15
	vmovdqa		%ymm1, %ymm13
	/* (1,2) */
	vpcmpgtq	%ymm10, %ymm9, %ymm0
	vpblendvb	%ymm0, %ymm10, %ymm9, %ymm1
	vpblendvb	%ymm0, %ymm9, %ymm10, %ymm10
	vmovdqa		%ymm1, %ymm9
	/* (5,6) */
	vpcmpgtq	%ymm14, %ymm13, %ymm0
	vpblendvb	%ymm0, %ymm14, %ymm13, %ymm1
	vpblendvb	%ymm0, %ymm13, %ymm14, %ymm14
	vmovdqa		%ymm1, %ymm13
	/* (0,4) */
	vpcmpgtq	%ymm12, %ymm8, %ymm0
	vpblendvb	%ymm0, %ymm12, %ymm8, %ymm1
	vpblendvb	%ymm0, %ymm8, %ymm12, %ymm12
	vmovdqa		%ymm1, %ymm8
	/* (3,7) */
	vpcmpgtq	%ymm15, %ymm11, %ymm0
	vpblendvb	%ymm0, %ymm15, %ymm11, %ymm1
	vpblendvb	%ymm0, %ymm11, %ymm15, %ymm15
	vmovdqa		%ymm1, %ymm11
	/* (1,5) */
	vpcmpgtq	%ymm13, %ymm9, %ymm0
	vpblendvb	%ymm0, %ymm13, %ymm9, %ymm1
	vpblendvb	%ymm0, %ymm9, %ymm13, %ymm13
	vmovdqa		%ymm1, %ymm9
	/* (2,6) */
	vpcmpgtq	%ymm14, %ymm10, %ymm0
	vpblendvb	%ymm0, %ymm14, %ymm10, %ymm1
	vpblendvb	%ymm0, %ymm10, %ymm14, %ymm14
	vmovdqa		%ymm1, %ymm10
	/* (1,4) */
	vpcmpgtq	%ymm12, %ymm9, %ymm0
	vpblendvb	%ymm0, %ymm12, %ymm9, %ymm1
	vpblendvb	%ymm0, %ymm9, %ymm12, %ymm12
	vmovdqa		%ymm1, %ymm9
	/* (3,6) */
	vpcmpgtq	%ymm14, %ymm11, %ymm0
	vpblendvb	%ymm0, %ymm14, %ymm11, %ymm1
	vpblendvb	%ymm0, %ymm11, %ymm14, %ymm14
	vmovdqa		%ymm1, %ymm11
	/* (2,4) */
	vpcmpgtq	%ymm12, %ymm10, %ymm0
	vpblendvb	%ymm0, %ymm12, %ymm10, %ymm1
	vpblendvb	%ymm0, %ymm10, %ymm12, %ymm12
	vmovdqa		%ymm1, %ymm10
	/* (3,5) */
	vpcmpgtq	%ymm13, %ymm11, %ymm0
	vpblendvb	%ymm0, %ymm13, %ymm11, %ymm1
	vpblendvb	%ymm0, %ymm11, %ymm13, %ymm13
	vmovdqa		%ymm1, %ymm11
	/* (3,4) */
	vpcmpgtq	%ymm12, %ymm11, %ymm0
	vpblendvb	%ymm0, %ymm12, %ymm11, %ymm1
	vpblendvb	%ymm0, %ymm11, %ymm12, %ymm12
	vmovdqa		%ymm1, %ymm11

	/* ---- transpose back to the memory layout ----
	 * Y0..Y7 = [ae be ce de] for e = 0..7
	 */
	vpunpcklqdq	%ymm9, %ymm8, %ymm0	/* [a0 a1 c0 c1] */
	vpunpcklqdq	%ymm11, %ymm10, %ymm1	/* [a2 a3 c2 c3] */
	vpunpckhqdq	%ymm9, %ymm8, %ymm2	/* [b0 b1 d0 d1] */
	vpunpckhqdq	%ymm11, %ymm10, %ymm3	/* [b2 b3 d2 d3] */
	vpunpcklqdq	%ymm13, %ymm12, %ymm4	/* [a4 a5 c4 c5] */
	vpunpcklqdq	%ymm15, %ymm14, %ymm5	/* [a6 a7 c6 c7] */
	vpunpckhqdq	%ymm13, %ymm12, %ymm6	/* [b4 b5 d4 d5] */
	vpunpckhqdq	%ymm15, %ymm14, %ymm7	/* [b6 b7 d6 d7] */
	vperm2i128	$0x20, %ymm1, %ymm0, %ymm8	/* [a0 a1 a2 a3] */
	vperm2i128	$0x20, %ymm3, %ymm2, %ymm10	/* [b0 b1 b2 b3] */
	vperm2i128	$0x20, %ymm5, %ymm4, %ymm9	/* [a4 a5 a6 a7] */
	vperm2i128	$0x20, %ymm7, %ymm6, %ymm11	/* [b4 b5 b6 b7] */
	vperm2i128	$0x31, %ymm1, %ymm0, %ymm12	/* [c0 c1 c2 c3] */
	vperm2i128	$0x31, %ymm3, %ymm2, %ymm14	/* [d0 d1 d2 d3] */
	vperm2i128	$0x31, %ymm5, %ymm4, %ymm13	/* [c4 c5 c6 c7] */
	vperm2i128	$0x31, %ymm7, %ymm6, %ymm15	/* [d4 d5 d6 d7] */

	/* ---- store (for a single group, only the first two registers
	 *      contain real data) ---- */
	vmovdqu	%ymm8,	 0(%r8)
	vmovdqu	%ymm9,	32(%r8)
	cmp	$32, %r10
	jne	.Ladvance
	vmovdqu	%ymm10,	64(%r8)
	vmovdqu	%ymm11,	96(%r8)
	vmovdqu	%ymm12,	128(%r8)
	vmovdqu	%ymm13,	160(%r8)
	vmovdqu	%ymm14,	192(%r8)
	vmovdqu	%ymm15,	224(%r8)

.Ladvance:
	lea	(%r8, %r10, 8), %r8	/* r8 += 8 * r10 bytes */
	sub	%r10, %r9
	jmp	.Ldispatch

.Ldone:
	ret
	.size	sort8, .-sort8
