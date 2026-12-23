/*
 * void sort8(long n, long *a);
 *
 * Sorts every consecutive group of 8 elements of a[] into ascending order,
 * in place.  n is a positive multiple of 8.
 *
 * Method (per group of 8 elements):
 *
 *   ymm0 = a[0..3]   (4 x 64-bit lanes)
 *   ymm1 = a[4..7]
 *
 *   1. sort the 4 lanes of ymm0    (Batcher: (0,1)(2,3)(0,2)(1,3)(1,2))
 *   2. sort the 4 lanes of ymm1    (same network)
 *   3. reverse ymm1, so that ymm0 ++ ymm1 is a bitonic sequence
 *   4. Batcher's bitonic merge of the 8 values:
 *        (0,4)(1,5)(2,6)(3,7)     -- lane-wise min/max of the two registers
 *        (0,2)(1,3) (4,6)(5,7)    -- half cleaner inside each register
 *        (0,1)(2,3) (4,5)(6,7)
 *
 * Compare-exchange of two 64-bit lanes inside one register is done as
 *
 *     P    = vpermq(reg) that puts each partner lane in place
 *     cmp  = (reg > P)                    -- vpcmpgtq (signed 64-bit)
 *     m    = replicate the decision bit over both lanes of every pair
 *     reg ^= ((reg ^ P) & m)              -- branch-free conditional swap
 *
 * so no blends, no scalar traffic and no temporary memory are needed.
 *
 * GNU as, AT&T syntax, System V ABI, x86-64 Linux.
 */

	.text
	.globl	sort8
	.type	sort8, @function
	.p2align 4

sort8:
	testq	%rdi, %rdi
	jle	.Lret
	leaq	(%rsi,%rdi,8),	%rcx		/* end = a + n */

	.p2align 4
.Lloop:
	vmovdqu	(%rsi),		%ymm0		/* x0 x1 x2 x3 */
	vmovdqu	32(%rsi),	%ymm1		/* x4 x5 x6 x7 */

	/* ---- sort x0..x3: (0,1)(2,3)(0,2)(1,3)(1,2) ---- */

	/* (0,1) and (2,3) */
	vpermq	$0xB1, %ymm0, %ymm2		/* x1 x0 x3 x2 */
	vpcmpgtq %ymm2, %ymm0, %ymm3		/* x0>x1, x1>x0, x2>x3, x3>x2 */
	vpermq	$0xA0, %ymm3, %ymm3		/* decision copied to both lanes */
	vpxor	%ymm2, %ymm0, %ymm4
	vpand	%ymm3, %ymm4, %ymm4
	vpxor	%ymm4, %ymm0, %ymm0

	/* (0,2) and (1,3) */
	vpermq	$0x4E, %ymm0, %ymm2		/* x2 x3 x0 x1 */
	vpcmpgtq %ymm2, %ymm0, %ymm3
	vpermq	$0x44, %ymm3, %ymm3
	vpxor	%ymm2, %ymm0, %ymm4
	vpand	%ymm3, %ymm4, %ymm4
	vpxor	%ymm4, %ymm0, %ymm0

	/* (1,2) */
	vpermq	$0xD8, %ymm0, %ymm2		/* x0 x2 x1 x3 */
	vpcmpgtq %ymm2, %ymm0, %ymm3
	vpermq	$0xD4, %ymm3, %ymm3
	vpxor	%ymm2, %ymm0, %ymm4
	vpand	%ymm3, %ymm4, %ymm4
	vpxor	%ymm4, %ymm0, %ymm0

	/* ---- sort x4..x7: (0,1)(2,3)(0,2)(1,3)(1,2) ---- */

	/* (0,1) and (2,3) */
	vpermq	$0xB1, %ymm1, %ymm2
	vpcmpgtq %ymm2, %ymm1, %ymm3
	vpermq	$0xA0, %ymm3, %ymm3
	vpxor	%ymm2, %ymm1, %ymm4
	vpand	%ymm3, %ymm4, %ymm4
	vpxor	%ymm4, %ymm1, %ymm1

	/* (0,2) and (1,3) */
	vpermq	$0x4E, %ymm1, %ymm2
	vpcmpgtq %ymm2, %ymm1, %ymm3
	vpermq	$0x44, %ymm3, %ymm3
	vpxor	%ymm2, %ymm1, %ymm4
	vpand	%ymm3, %ymm4, %ymm4
	vpxor	%ymm4, %ymm1, %ymm1

	/* (1,2) */
	vpermq	$0xD8, %ymm1, %ymm2
	vpcmpgtq %ymm2, %ymm1, %ymm3
	vpermq	$0xD4, %ymm3, %ymm3
	vpxor	%ymm2, %ymm1, %ymm4
	vpand	%ymm3, %ymm4, %ymm4
	vpxor	%ymm4, %ymm1, %ymm1

	/* ---- reverse the high half: the 8 values are now bitonic ---- */
	vpermq	$0x1B, %ymm1, %ymm1		/* x7 x6 x5 x4 */

	/* ---- bitonic merge of the 8 values ---- */

	/* half cleaner: (0,4)(1,5)(2,6)(3,7) -> min to ymm0, max to ymm1 */
	vpcmpgtq %ymm1, %ymm0, %ymm3
	vpxor	%ymm1, %ymm0, %ymm4
	vpand	%ymm3, %ymm4, %ymm4
	vpxor	%ymm4, %ymm0, %ymm0
	vpxor	%ymm4, %ymm1, %ymm1

	/* each half is bitonic of length 4: (0,2)(1,3) / (4,6)(5,7) */
	vpermq	$0x4E, %ymm0, %ymm2
	vpcmpgtq %ymm2, %ymm0, %ymm3
	vpermq	$0x44, %ymm3, %ymm3
	vpxor	%ymm2, %ymm0, %ymm4
	vpand	%ymm3, %ymm4, %ymm4
	vpxor	%ymm4, %ymm0, %ymm0

	vpermq	$0x4E, %ymm1, %ymm2
	vpcmpgtq %ymm2, %ymm1, %ymm3
	vpermq	$0x44, %ymm3, %ymm3
	vpxor	%ymm2, %ymm1, %ymm4
	vpand	%ymm3, %ymm4, %ymm4
	vpxor	%ymm4, %ymm1, %ymm1

	/* (0,1)(2,3) / (4,5)(6,7) */
	vpermq	$0xB1, %ymm0, %ymm2
	vpcmpgtq %ymm2, %ymm0, %ymm3
	vpermq	$0xA0, %ymm3, %ymm3
	vpxor	%ymm2, %ymm0, %ymm4
	vpand	%ymm3, %ymm4, %ymm4
	vpxor	%ymm4, %ymm0, %ymm0

	vpermq	$0xB1, %ymm1, %ymm2
	vpcmpgtq %ymm2, %ymm1, %ymm3
	vpermq	$0xA0, %ymm3, %ymm3
	vpxor	%ymm2, %ymm1, %ymm4
	vpand	%ymm3, %ymm4, %ymm4
	vpxor	%ymm4, %ymm1, %ymm1

	/* ---- store the sorted group and advance ---- */
	vmovdqu	%ymm0, (%rsi)
	vmovdqu	%ymm1, 32(%rsi)
	addq	$64, %rsi
	cmpq	%rcx, %rsi
	jb	.Lloop

	vzeroupper
.Lret:
	ret

	.size	sort8, .-sort8
	.section .note.GNU-stack,"",@progbits
