	.file	"sort8.S"

	.text

/*
 * void sort8(long n, long *a)
 *
 * Sorts every block of 8 consecutive longs of a[] in place:
 *     for 0 <= g < n/8 :  a[8g] <= a[8g+1] <= ... <= a[8g+7]
 * The groups are independent -- this is not a whole-array sort.
 *
 * System V AMD64:  rdi = n (long), rsi = a (long*), no return value.
 *
 * ---- algorithm (per group of 8 longs = 2 x ymm) -----------------
 *   1.  ymm0 = a[8g .. 8g+3],   ymm1 = a[8g+4 .. 8g+7]
 *   2.  sort ymm0 and ymm1  (5-comparator 4-sort network each)
 *   3.  ymm1 := reverse(ymm1)   ->  ymm0 || ymm1 is bitonic
 *   4.  half cleaner:  d    = (ymm0 ^ ymm1) & (ymm0 > ymm1)
 *                      ymm0 = ymm0 ^ d  = lane-wise min = 4 smallest
 *                      ymm1 = ymm1 ^ d  = lane-wise max = 4 largest
 *                      (every element of ymm0 <= every element of ymm1)
 *   5.  bitonic 4-sort of ymm0 and ymm1 (2 stages each)
 *   6.  store the two vectors back   ->  a[8g .. 8g+7] sorted
 *
 * All comparisons are signed 64-bit (vpcmpgtq), so negative values,
 * duplicates, INT64_MIN and INT64_MAX are handled correctly.
 *
 * NOTE: vpblendvpd is NOT used, because not every assembler accepts the
 * four-operand, arbitrary-mask form.  Min/max are built from the compare
 * mask with xor/and instead:
 *      min = v ^ ((v ^ t) & (v > t))
 *      max = t ^ ((v ^ t) & (v > t))
 * which is exactly equivalent and only uses vpxor / vpand / vpcmpgtq.
 * Lane selection uses vpblendd with an immediate (accepted fine).
 *
 * Only AVX and AVX2 instructions are used (no AVX-512, no calls).
 * All loads/stores are unaligned (a long* is only 8-byte aligned).
 *
 * Registers:  rdi, rsi kept; r9 = running group pointer p,
 * r10 = end = a + 8*(n & ~7);  ymm2/ymm5/ymm6/ymm7 are scratch.
 * Everything used is caller-saved, nothing is pushed and no frame is
 * built, so no register save/restore is required.
 *
 * ---- STEP v, pimm, bimm ------------------------------------------
 * One comparator stage of a 4-lane sorting network on %ymm<v>:
 *   t = vpermq(pimm, v);  compare v against t lane-wise; write back
 *   min at the lanes whose bit in bimm is 0, max where it is 1.
 *   Clobbers ymm2, ymm5, ymm6, ymm7.  v must not be 2, 5, 6 or 7.
 * ------------------------------------------------------------------
 */
	.macro	STEP	v, pimm, bimm
	vpermq		$\pimm, %ymm\v, %ymm2	/* t    = perm(v)               */
	vpcmpgtq	%ymm2, %ymm\v, %ymm5	/* mask = (v > t)   (signed)    */
	vpxor		%ymm\v, %ymm2, %ymm6	/* d    = v ^ t                 */
	vpand		%ymm5, %ymm6, %ymm6	/* d   &= mask                  */
	vpxor		%ymm2, %ymm6, %ymm7	/* MAX  = t ^ d                 */
	vpxor		%ymm\v, %ymm6, %ymm6	/* MIN  = v ^ d                 */
	vpblendd	$\bimm, %ymm7, %ymm6, %ymm\v
	.endm

	.p2align	4
	.globl	sort8
	.type	sort8, @function
sort8:
	/* rdi = n, rsi = a ------------------------------------------- */
	movq	%rdi, %r10
	andq	$-8, %r10			/* r10 = n & ~7               */
	leaq	(%rsi,%r10,8), %r10		/* r10 = end = a + 8*(n & ~7) */
	movq	%rsi, %r9			/* r9  = p (group pointer)    */

	.p2align	4
.Lgroup:
	cmpq	%r10, %r9
	jae	.Ltail				/* no whole group left        */

	vmovdqu	(%r9), %ymm0			/* A = a[8g .. 8g+3]          */
	vmovdqu	32(%r9), %ymm1			/* B = a[8g+4 .. 8g+7]        */

	/*
	 * ---- sort the first quadruple -------------------------------
	 * 4-network: (0,1)(2,3) | (0,2)(1,3) | (1,2)
	 *   vpermq selectors: 0xB1 = (1,0,3,2), 0x4E = (2,3,0,1),
	 *                     0xD8 = (0,2,1,3)
	 *   vpblendd: 0xCC takes lanes 1,3 from max; 0xF0 takes lanes
	 *   2,3 from max; 0x30 takes lane 2 from max.
	 */
	STEP	0, 0xB1, 0xCC
	STEP	0, 0x4E, 0xF0
	STEP	0, 0xD8, 0x30

	/* ---- sort the second quadruple ------------------------------ */
	STEP	1, 0xB1, 0xCC
	STEP	1, 0x4E, 0xF0
	STEP	1, 0xD8, 0x30

	/* ---- bitonic merge of the two ascending quadruples ----------
	 * B' = reverse(B) = (b3,b2,b1,b0);  A || B' is bitonic, so the
	 * lane-wise min/max of (A, B') is the half cleaner:
	 *   L = min(A,B') holds the 4 smallest values, U = max(A,B')
	 *   the 4 largest ones, and every l in L is <= every u in U.
	 */
	vpermq		$0x1B, %ymm1, %ymm1	/* B' = (b3,b2,b1,b0)         */
	vpcmpgtq	%ymm1, %ymm0, %ymm5	/* mask = (A > B')            */
	vpxor		%ymm0, %ymm1, %ymm2	/* d = A ^ B'                 */
	vpand		%ymm5, %ymm2, %ymm2	/* d &= mask                  */
	vpxor		%ymm0, %ymm2, %ymm0	/* L = min(A,B') = 4 smallest */
	vpxor		%ymm1, %ymm2, %ymm1	/* U = max(A,B') = 4 largest  */
	/*
	 * L and U are bitonic 4-sequences; sort each with the bitonic
	 * 4-network: half cleaner at distance 2, then the two adjacent
	 * pairs.
	 */
	STEP	0, 0x4E, 0xF0
	STEP	0, 0xB1, 0xCC

	STEP	1, 0x4E, 0xF0
	STEP	1, 0xB1, 0xCC

	vmovdqu	%ymm0, (%r9)			/* 4 smallest                 */
	vmovdqu	%ymm1, 32(%r9)			/* 4 largest                  */

	addq	$64, %r9			/* next group (8 longs)       */
	jmp	.Lgroup

	/*
	 * Defensive tail: only taken if n is not a multiple of 8 (never
	 * happens for valid input).  Sort the remaining r = n & 7 longs
	 * that start exactly at "end" with a scalar insertion sort that
	 * only touches the array itself.
	 */
.Ltail:
	movq	%rdi, %rdx
	andq	$7, %rdx			/* r = n & 7 (0..7)           */
	movq	$1, %rcx			/* i = 1                      */
.Louter:
	cmpq	%rdx, %rcx
	jae	.Ldone				/* i >= r -> finished         */
	movq	(%r10,%rcx,8), %rax		/* key = tail[i]              */
	leaq	-1(%rcx), %r8			/* j = i-1                    */
.Linner:
	testq	%r8, %r8
	js	.Linsert			/* j < 0 -> insert            */
	movq	(%r10,%r8,8), %r11		/* tail[j]                    */
	cmpq	%rax, %r11
	jle	.Linsert			/* tail[j] <= key -> done     */
	movq	%r11, 8(%r10,%r8,8)		/* tail[j+1] = tail[j]        */
	decq	%r8
	jmp	.Linner
.Linsert:
	movq	%rax, 8(%r10,%r8,8)		/* tail[j+1] = key            */
	incq	%rcx
	jmp	.Louter

.Ldone:
	vzeroupper				/* no AVX-SSE penalty         */
	ret

	.size	sort8, .-sort8

	.section	.note.GNU-stack,"",@progbits
