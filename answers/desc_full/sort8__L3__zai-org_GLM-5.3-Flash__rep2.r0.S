/*
 * sort8(long n, long *a)
 *
 * Sorts each consecutive group of 8 longs (64-bit signed) into ascending
 * order, in place.  n is a positive multiple of 8 (runtime value).
 *
 * Method: a classic 6-stage bitonic sorting network on 8 elements,
 * executed with AVX2.  The 8 elements of a group are held in two 256-bit
 * registers: v0 = a[0..3], v1 = a[4..7] (4 qwords per register).
 *
 *   - A "within-register stage" (macro stage4) performs 4 independent
 *     compare-exchanges in one register: a vpermq creates the mirrored
 *     copy, vpm insq/vpmaxsq compute min/max lanes, vpblendd puts each
 *     lane's result into the right position (direction encoded in mask).
 *   - The central "half-cleaner" stage compares a[i] with a[i+4] for
 *     i = 0..3 across the two registers using plain vpm insq/vpmaxsq.
 *
 * Network (min always goes to the lower position for ascending parts):
 *   S1: pairs (0,1)(2,3) ascending  | (4,5)(6,7) descending
 *   S2: pairs (0,2)(1,3) ascending  | (4,6)(5,7) descending
 *   S3: pairs (0,1)(2,3) ascending  | (4,5)(6,7) descending
 *   S4: (0,4)(1,5)(2,6)(3,7) half-cleaner, min -> low half
 *   S5: (0,2)(1,3)(4,6)(5,7) ascending
 *   S6: (0,1)(2,3)(4,5)(6,7) ascending
 *
 * Shuffle immediates (vpermq lane selects, dst lane j <- src lane sel_j):
 *   0xB1 -> [1,0,3,2]  (adjacent pairs)    0x4E -> [2,3,0,1]  (stride-2 pairs)
 * Blend immediates (vpblendd: bit=1 take ymm3=max copy, bit=0 take mn):
 *   S1 asc = 0x3C   S1 desc = 0xC3
 *   S2 asc = 0xF0   S2 desc = 0x0F
 *   S3 asc = 0xCC   S3 desc = 0x33
 */

	.text
	.globl	sort8
	.type	sort8, @function

/* stage4 REG, SHUF, MASK:
 * one within-register stage: 4 parallel compare-exchanges on REG.
 * ymm2/y mm3 are scratch. */
.macro	stage4	r, s, v
	vpermq	$\s, \r, %ymm2		/* ymm2 = r permuted by pairing   */
	vpmaxsq	%ymm2, \r, %ymm3	/* ymm3 = max lane values         */
	vpminsq	%ymm2, \r, \r		/* \r   = min lane values         */
	vpblendd $\v, %ymm3, \r, \r	/* place min/max in correct lanes */
.endm

	.p2align 5
sort8:
	/* rdi = n, rsi = a */
	leaq	(%rsi,%rdi,8), %rdx		/* end = a + 8*n bytes */
	.p2align 4
.Lloop:
	vmovdqu	(%rsi), %ymm0			/* v0 = a[0..3] */
	vmovdqu	32(%rsi), %ymm1			/* v1 = a[4..7] */

	/* S1: make bitonic pairs (v0 ascending, v1 descending) */
	stage4	%ymm0, 0xB1, 0x3C
	stage4	%ymm1, 0xB1, 0xC3
	/* S2 */
	stage4	%ymm0, 0x4E, 0xF0
	stage4	%ymm1, 0x4E, 0x0F
	/* S3: v0 = a[0..3] ascending, v1 = a[4..7] descending */
	stage4	%ymm0, 0xB1, 0xCC
	stage4	%ymm1, 0xB1, 0x33

	/* S4: half-cleaner, compare a[i] with a[i+4], min into low half */
	vmovdqa	%ymm1, %ymm2
	vpmaxsq	%ymm0, %ymm1, %ymm1		/* v1 = max(v0, v1) */
	vpminsq	%ymm2, %ymm0, %ymm0		/* v0 = min(v0, v1) */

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
