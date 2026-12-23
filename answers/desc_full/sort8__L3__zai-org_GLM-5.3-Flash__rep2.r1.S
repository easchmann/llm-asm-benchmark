/*
 * sort8(long n, long *a)
 *
 * Sorts each consecutive group of 8 longs (64-bit signed) into ascending
 * order, in place.  n is a positive multiple of 8 (runtime value).
 *
 * Method: a classic 6-stage bitonic sorting network on 8 elements,
 * executed with AVX2 only.  The 8 elements of a group are held in two
 * 256-bit registers: ymm0 = a[0..3], ymm1 = a[4..7] (4 qwords each).
 *
 * IMPORTANT: there is NO packed 64-bit min/max instruction (vpminsq /
 * vpmaxsq) in AVX2 — those require AVX-512 and would raise SIGILL on a
 * machine without AVX-512.  Instead each compare-exchange is built from
 *   - vpermq      : bring the partner value into the same lane
 *   - vpcmpgtq    : AVX2 64-bit signed greater-than mask
 *   - vpblendvb   : build per-lane min and max arrangements from the mask
 *   - vpblendd    : place min/max into the correct lane per direction
 *
 * Shuffle immediates (vpermq: dst lane j <- src lane sel_j):
 *   0xB1 -> [1,0,3,2]  partner = i^1 (pairs (0,1),(2,3))
 *   0x4E -> [2,3,0,1]  partner = i^2 (pairs (0,2),(1,3))
 * vpblendd immediates (bit=1 take ymm3 = max arrangement, 0 take ymm2 = min):
 *   pairing 0xB1: asc = 0xCC   desc = 0x33
 *   pairing 0x4E: asc = 0xF0   desc = 0x0F
 *
 * Network (ascending overall):
 *   S1: pairs (0,1)(2,3) ascending  | (4,5)(6,7) descending
 *   S2: pairs (0,2)(1,3) ascending  | (4,6)(5,7) descending
 *   S3: pairs (0,1)(2,3) ascending  | (4,5)(6,7) descending
 *   S4: (0,4)(1,5)(2,6)(3,7) half-cleaner, min -> low half
 *   S5: (0,2)(1,3)(4,6)(5,7) ascending
 *   S6: (0,1)(2,3)(4,5)(6,7) ascending
 */

	.text
	.globl	sort8
	.type	sort8, @function

/* stage4 REG, SHUF, DIR:
 * One within-register stage: 4 parallel compare-exchanges on REG.
 * SHUF is the vpermq immediate giving the partner map, DIR is the
 * vpblendd immediate selecting min(0)/max(1) per dword lane.
 * Each lane i of REG holds x_i; ymm4 gets x_{partner(i)}.
 * ymm3 = mask (x_i > partner), ymm2 = per-lane min, ymm3 = per-lane max.
 * Clobbers ymm2, ymm3, ymm4. */
.macro	stage4	reg, shuf, dir
	vpermq	$\shuf, \reg, %ymm4	/* ymm4 = partner values          */
	vpcmpgtq %ymm4, \reg, %ymm3	/* ymm3 = (x_i > partner) mask    */
	vpblendvb %ymm3, %ymm4, \reg, %ymm2 /* ymm2 = min per lane        */
	vpblendvb %ymm3, \reg, %ymm4, %ymm3 /* ymm3 = max per lane        */
	vpblendd $\dir, %ymm2, %ymm3, \reg  /* min/max into right lanes   */
.endm

	.p2align 5
sort8:
	/* rdi = n, rsi = a */
	leaq	(%rsi,%rdi,8), %rdx		/* end = a + n elements (bytes) */
	.p2align 4
.Lloop:
	vmovdqu	(%rsi), %ymm0			/* v0 = a[0..3] */
	vmovdqu	32(%rsi), %ymm1			/* v1 = a[4..7] */

	/* S1: make bitonic pairs (v0 ascending, v1 descending) */
	stage4	%ymm0, 0xB1, 0xCC
	stage4	%ymm1, 0xB1, 0x33
	/* S2 */
	stage4	%ymm0, 0x4E, 0xF0
	stage4	%ymm1, 0x4E, 0x0F
	/* S3: v0 = a[0..3] ascending, v1 = a[4..7] descending */
	stage4	%ymm0, 0xB1, 0xCC
	stage4	%ymm1, 0xB1, 0x33

	/* S4: half-cleaner, compare a[i] with a[i+4], min into low half */
	vmovdqa	%ymm0, %ymm3
	vpcmpgtq %ymm1, %ymm0, %ymm2	/* ymm2 = (v0 > v1) mask          */
	vpblendvb %ymm2, %ymm1, %ymm0, %ymm0 /* v0 = min(v0, v1)          */
	vpblendvb %ymm2, %ymm3, %ymm1, %ymm1 /* v1 = max(v0, v1)          */

	/* S5: bitonic merge of each 4-block, ascending */
	stage4	%ymm0, 0x4E, 0xF0
	stage4	%ymm1, 0x4E, 0xF0
	/* S6 */
	stage4	%ymm0, 0xB1, 0xCC
	stage4	%ymm1, 0xB1, 0xCC

	vmovdqu	%ymm0, (%rsi)
	vmovdqu	%ymm1, 32(%rsi)
	addq	$64, %rsi
	cmpq	%rdx, %rsi
	jb	.Lloop

	vzeroupper
	ret

	.size	sort8, .-sort8
