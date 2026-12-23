/*
 * sort8(long n, long *a)
 *
 * Sorts each consecutive group of 8 longs (64-bit signed, ascending)
 * in place.  n is a runtime value, guaranteed a positive multiple of 8.
 * AVX2 only (no AVX-512).
 *
 * The 8 elements of a group live in two 256-bit registers:
 *   ymm0 = a[0..3], ymm1 = a[4..7]   (qword lanes 0..3 = elements)
 *
 * There is NO packed 64-bit min/max in AVX2 (that is AVX-512 territory:
 * vpminsq/vpmaxsq would #UD here), so each network stage is implemented
 * as 4 parallel compare-exchanges done as a conditional swap:
 *
 *   m_j = (x_j > x_partner(j))        vpcmpgtq  (qword granularity)
 *   s_j = m_j XOR c_j                 vpxor with constant c from .rodata
 *   x_j := s_j ? x_partner(j) : x_j   vpblendvb
 *
 * The direction constant encodes c_j = high_j XOR d_pair(j) where
 * high_j = 1 if partner(j) < j (lane holds the upper index of its pair)
 * and d_pair = 1 for a descending pair.  Algebra: an ASCENDING pair must
 * exchange exactly when the *lower* lane holds the larger value
 * (s_low = m_low, s_high = !m_high); a DESCENDING pair must exchange
 * exactly when the lower lane holds the smaller value
 * (s_low = !m_low, s_high = m_high).  Ties are harmless (m=0 both lanes,
 * and exchanged equal values are equal).
 *
 * Shuffle immediates (vpermq: dst lane j <- src lane imm[2j+1:2j]):
 *   0xB1 -> partner = lane ^ 1  (pairs (0,1),(2,3))
 *   0x4E -> partner = lane ^ 2  (pairs (0,2),(1,3)); high lanes 2,3
 *
 * Bitonic network (ascending overall):
 *   S1: (0,1)asc (2,3)desc | (4,5)desc (6,7)asc
 *   S2: (0,2)(1,3) asc     | (4,6)(5,7) desc
 *   S3: (0,1)(2,3) asc     | (4,5)(6,7) desc
 *       -> ymm0 ascending ymm1 descending (bitonic halves)
 *   S4: cross half-cleaner (i, i+4): min to low half
 *   S5: (0,2)(1,3)(4,6)(5,7) ascending
 *   S6: (0,1)(2,3)(4,5)(6,7) ascending
 */

	.text
	.globl	sort8
	.type	sort8, @function

/* chx REG, SHUF, CON:
 * 4 simultaneous conditional exchanges inside REG.
 * SHUF  : vpermq immediate giving the partner map.
 * CON   : rip-relative .rodata constant, all-ones qword in lane j iff
 *         the take-partner decision for lane j must be inverted.
 * Clobbers ymm4, ymm5. */
.macro	chx	reg, shuf, con
	vpermq	$\shuf, \reg, %ymm4		/* ymm4 = partner values        */
	vpcmpgtq %ymm4, \reg, %ymm5		/* m_j = (x_j > partner_j)      */
	vpxor	\con(%rip), %ymm5, %ymm5	/* s_j = m_j XOR c_j            */
	vpblendvb %ymm5, %ymm4, \reg, \reg	/* take partner where s_j=1     */
.endm

	.p2align 5
sort8:
	/* rdi = n (elements), rsi = a */
	leaq	(%rsi,%rdi,8), %rdx		/* rdx = one past last element  */
	.p2align 4
.Lloop:
	vmovdqu	(%rsi), %ymm0			/* v0 = a[0..3] */
	vmovdqu	32(%rsi), %ymm1			/* v1 = a[4..7] */

	/* S1: (0,1)asc (2,3)desc | (4,5)desc (6,7)asc */
	chx	%ymm0, 0xB1, .Lc_ad
	chx	%ymm1, 0xB1, .Lc_da
	/* S2: (0,2)(1,3) ascending | (4,6)(5,7) descending */
	chx	%ymm0, 0x4E, .Lc_4aa
	chx	%ymm1, 0x4E, .Lc_4dd
	/* S3: (0,1)(2,3) ascending | (4,5)(6,7) descending   */
	chx	%ymm0, 0xB1, .Lc_aa
	chx	%ymm1, 0xB1, .Lc_dd

	/* Now ymm0 = bitonic ascending [0..3], ymm1 = bitonic descending [4..7] */

	/* S4: cross half-cleaner, compare a[i] with a[i+4], min to low half */
	vmovdqa	%ymm0, %ymm3
	vpcmpgtq %ymm1, %ymm0, %ymm5	/* m = (a[i] > a[i+4])            */
	vpblendvb %ymm5, %ymm1, %ymm0, %ymm0 /* a[i]   = min             */
	vpblendvb %ymm5, %ymm3, %ymm1, %ymm1 /* a[i+4] = max             */

	/* S5: (0,2)(1,3)(4,6)(5,7) ascending */
	chx	%ymm0, 0x4E, .Lc_4aa
	chx	%ymm1, 0x4E, .Lc_4aa
	/* S6: (0,1)(2,3)(4,5)(6,7) ascending */
	chx	%ymm0, 0xB1, .Lc_aa
	chx	%ymm1, 0xB1, .Lc_aa

	vmovdqu	%ymm0, (%rsi)
	vmovdqu	%ymm1, 32(%rsi)
	addq	$64, %rsi
	cmpq	%rdx, %rsi
	jb	.Lloop

	vzeroupper
	ret

	.size	sort8, .-sort8

/* Direction constants: one qword per element lane (lanes 0..3 of the
 * register = elements in ascending index order).  All-ones (helpfulForm:
 * -1) iff c_j = 1, i.e. iff the take-partner decision must be inverted
 * from the raw "bigger than partner" comparison. */
	.section .rodata
	.p2align 5
.Lc_aa:					/* 0xB1 both pairs ascending  */
	.quad	0, -1, 0, -1
.Lc_ad:					/* 0xB1 (0,1) asc, (2,3) desc */
	.quad	0, -1, -1, 0
.Lc_da:					/* 0xB1 (0,1) desc, (2,3) asc */
	.quad	-1, 0, 0, -1
.Lc_dd:					/* 0xB1 both pairs descending */
	.quad	-1, 0, -1, 0
.Lc_4aa:				/* 0x4E both pairs ascending  */
	.quad	0, 0, -1, -1
.Lc_4dd:				/* 0x4E both pairs descending */
	.quad	-1, -1, 0, 0
