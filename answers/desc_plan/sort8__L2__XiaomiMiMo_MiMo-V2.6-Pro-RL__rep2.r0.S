/*
 * void sort8(long n, long *a)
 *
 * Sorts every block of 8 consecutive elements of `a` in ascending order,
 * in place.  `n` is a positive multiple of 8 (values of n that are not a
 * multiple of 8 are handled gracefully: full groups first, then the
 * remaining n&7 elements are sorted with a small scalar insertion sort).
 *
 * x86-64 System V, GNU as (AT&T), AVX2 only (no AVX-512).
 * No other function is called; no stack is used.
 *
 * Per group of 8 elements (two 256-bit registers, 4 x int64 each) a fixed
 * bitonic sorting network is executed:
 *   A: 3 stages  -> half 0 (ymm0) sorted ascending
 *   B: 3 stages  -> half 1 (ymm1) sorted descending
 *      [ymm0 | ymm1] is now bitonic
 *   C: 3 stages  -> bitonic merge -> all 8 elements ascending
 *
 * Signed 64-bit min/max (missing before AVX-512) are built as
 *      m   = vpcmpgtq(x, y)      ; m[i] = x[i] > y[i]
 *      min = vpblendvb(m, y, x)  ; = x < y ? x : y
 *      max = vpblendvb(m, x, y)  ; = x < y ? y : x
 * (here AT&T operand order: vpblendvb mask, src2, src1, dest,
 *                           vpcmpgtq srcB, srcA, dest => srcA > srcB).
 *
 * Note on the plan: the "shuffle" immediate that swaps qwords 2 and 3 of a
 * ymm register while leaving qwords 0,1 alone is 0x6 (not 0xC -- that value
 * duplicates qword3), and the upper half is sorted *directly* descending, so
 * no separate lane-reversal `vpermq` is needed.  The `vperm2i128`
 * immediates are 0x20 (|[min_low][max_low]|) and 0x02 (|[max_low][min_low]|).
 */

	.text

	.globl	sort8
	.type	sort8, @function
sort8:
	testq	%rdi, %rdi
	jle	.Lend			/* nothing to do for n <= 0           */

	movq	%rdi, %rcx
	andq	$-8, %rcx		/* %rcx = n & ~7  (elements in full groups) */
	leaq	(%rsi,%rcx,8), %rdx	/* %rdx = a + 8*(n & ~7): end of full groups */
	movq	%rdi, %r9
	andq	$7, %r9			/* %r9  = n & 7   (tail length)             */
	movq	%rsi, %rcx		/* %rcx = pointer to current group          */

   /* ==================== one group of 8 elements ==================== */
.Lgroup:
	cmpq	%rdx, %rcx
	jae	.Ltail

	vmovdqu	(%rcx), %ymm0		/* ymm0 = [e0 e1 e2 e3]             */
	vmovdqu	32(%rcx), %ymm1		/* ymm1 = [e4 e5 e6 e7]             */

	/* --- A1: pairs (0,1) up , (2,3) down -------------------------- */
	vpermilpd	$0x5, %ymm0, %ymm2	/* ymm2 = [x1 x0 x3 x2]         */
	vpcmpgtq	%ymm2, %ymm0, %ymm3	/* mask = x > s                 */
	vpblendvb	%ymm3, %ymm2, %ymm0, %ymm4	/* min = [m01 m01 m23 m23] */
	vpblendvb	%ymm3, %ymm0, %ymm2, %ymm5	/* max = [M01 M01 M23 M23] */
	vpunpcklqdq	%ymm5, %ymm4, %ymm0	/* [m01 M01 m23 M23]             */
	vpermilpd	$0x6, %ymm0, %ymm0	/* [m01 M01 M23 m23] (swap 2,3)  */

	/* --- A2: pairs (0,2), (1,3) up -------------------------------- */
	vpermq		$0x4E, %ymm0, %ymm2	/* ymm2 = [x2 x3 x0 x1]         */
	vpcmpgtq	%ymm2, %ymm0, %ymm3
	vpblendvb	%ymm3, %ymm2, %ymm0, %ymm4	/* [m02 m13 m02 m13]     */
	vpblendvb	%ymm3, %ymm0, %ymm2, %ymm5	/* [M02 M13 M02 M13]     */
	vperm2i128	$0x20, %ymm5, %ymm4, %ymm0	/* [m02 m13 M02 M13]     */

	/* --- A3: pairs (0,1), (2,3) up -> ymm0 ascending -------------- */
	vpermilpd	$0x5, %ymm0, %ymm2
	vpcmpgtq	%ymm2, %ymm0, %ymm3
	vpblendvb	%ymm3, %ymm2, %ymm0, %ymm4
	vpblendvb	%ymm3, %ymm0, %ymm2, %ymm5
	vpunpcklqdq	%ymm5, %ymm4, %ymm0	/* e0..e3 sorted ascending      */

	/* --- B1: pairs (0,1) down , (2,3) up -------------------------- */
	vpermilpd	$0x5, %ymm1, %ymm2
	vpcmpgtq	%ymm2, %ymm1, %ymm3
	vpblendvb	%ymm3, %ymm2, %ymm1, %ymm4	/* min                    */
	vpblendvb	%ymm3, %ymm1, %ymm2, %ymm5	/* max                    */
	vpunpcklqdq	%ymm4, %ymm5, %ymm1	/* [M01 m01 M23 m23]            */
	vpermilpd	$0x6, %ymm1, %ymm1	/* [M01 m01 m23 M23]            */

	/* --- B2: pairs (0,2), (1,3) down ------------------------------ */
	vpermq		$0x4E, %ymm1, %ymm2
	vpcmpgtq	%ymm2, %ymm1, %ymm3
	vpblendvb	%ymm3, %ymm2, %ymm1, %ymm4
	vpblendvb	%ymm3, %ymm1, %ymm2, %ymm5
	vperm2i128	$0x02, %ymm5, %ymm4, %ymm1	/* [M02 M13 m02 m13]     */

	/* --- B3: pairs (0,1), (2,3) down -> ymm1 descending ----------- */
	vpermilpd	$0x5, %ymm1, %ymm2
	vpcmpgtq	%ymm2, %ymm1, %ymm3
	vpblendvb	%ymm3, %ymm2, %ymm1, %ymm4
	vpblendvb	%ymm3, %ymm1, %ymm2, %ymm5
	vpunpcklqdq	%ymm4, %ymm5, %ymm1	/* e4..e7 sorted descending     */

	/* --- C1: merge stage 1: compare (i, i+4), up ------------------ */
	vpcmpgtq	%ymm1, %ymm0, %ymm3	/* mask = ymm0 > ymm1           */
	vpblendvb	%ymm3, %ymm1, %ymm0, %ymm6	/* ymm6 = min half       */
	vpblendvb	%ymm3, %ymm0, %ymm1, %ymm7	/* ymm7 = max half       */

	/* --- C2: merge stage 2: pairs (i,i+2) in each half ------------ */
	vpermq		$0x4E, %ymm6, %ymm2
	vpcmpgtq	%ymm2, %ymm6, %ymm3
	vpblendvb	%ymm3, %ymm2, %ymm6, %ymm4
	vpblendvb	%ymm3, %ymm6, %ymm2, %ymm5
	vperm2i128	$0x20, %ymm5, %ymm4, %ymm6

	vpermq		$0x4E, %ymm7, %ymm2
	vpcmpgtq	%ymm2, %ymm7, %ymm3
	vpblendvb	%ymm3, %ymm2, %ymm7, %ymm4
	vpblendvb	%ymm3, %ymm7, %ymm2, %ymm5
	vperm2i128	$0x20, %ymm5, %ymm4, %ymm7

	/* --- C3: merge stage 3: pairs (i,i+1) in each half -> ymm0/1 -- */
	vpermilpd	$0x5, %ymm6, %ymm2
	vpcmpgtq	%ymm2, %ymm6, %ymm3
	vpblendvb	%ymm3, %ymm2, %ymm6, %ymm4
	vpblendvb	%ymm3, %ymm6, %ymm2, %ymm5
	vpunpcklqdq	%ymm5, %ymm4, %ymm0	/* group lanes 0..3 sorted      */

	vpermilpd	$0x5, %ymm7, %ymm2
	vpcmpgtq	%ymm2, %ymm7, %ymm3
	vpblendvb	%ymm3, %ymm2, %ymm7, %ymm4
	vpblendvb	%ymm3, %ymm7, %ymm2, %ymm5
	vpunpcklqdq	%ymm5, %ymm4, %ymm1	/* group lanes 4..7 sorted      */

	vmovdqu	%ymm0, (%rcx)
	vmovdqu	%ymm1, 32(%rcx)

	addq	$64, %rcx
	jmp	.Lgroup

   /* ============ trailing (n & 7) elements: scalar insertion sort == */
.Ltail:
	leaq	(%rdx,%r9,8), %r8	/* one past the last element        */
	leaq	8(%rdx), %rax		/* i = begin + 1                    */
.Lins:
	cmpq	%r8, %rax
	jae	.Lend
	movq	(%rax), %r10		/* key = a[i]                       */
	movq	%rax, %rcx		/* j = i                            */
.Lins_in:
	cmpq	%rdx, %rcx
	jbe	.Lins_st		/* j <= begin                       */
	movq	-8(%rcx), %r11		/* a[j-1]                           */
	cmpq	%r10, %r11
	jle	.Lins_st		/* a[j-1] <= key  -> insert here    */
	movq	%r11, (%rcx)		/* a[j] = a[j-1]                    */
	subq	$8, %rcx
	jmp	.Lins_in
.Lins_st:
	movq	%r10, (%rcx)		/* a[j] = key                       */
	addq	$8, %rax
	jmp	.Lins

.Lend:
	vzeroupper
	ret

	.size	sort8, .-sort8
