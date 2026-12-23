/*  sort8.S  --  sort each consecutive group of 8 longs in place
 *
 *  void sort8(long n, long *a);
 *
 *  ABI:  System V, x86-64 Linux, GNU assembler (AT&T syntax).
 *        %rdi = n (positive multiple of 8), %rsi = a.
 *  Only AVX/AVX2 (no AVX-512).  Leaf function: no calls, no stack
 *  usage, no callee-saved registers touched.
 *
 *  Per group of 8 longs (= 64 bytes = two 256-bit vectors):
 *      %ymm0 = A = a[4g+0 .. 4g+3]   (lane i == a[4g+i])
 *      %ymm1 = B = a[4g+4 .. 4g+7]   (lane i == a[4g+4+i])
 *  Sorted with the 24-comparator Batcher bitonic network for n = 8:
 *
 *   stage  dist  pairs (0-based indices)             directions
 *     1     1    (0,1)(2,3)(4,5)(6,7)                A D A D
 *     2     2    (0,2)(1,3)(4,6)(5,7)                A A D D
 *     3     1    (0,1)(2,3)(4,5)(6,7)                A A D D
 *     4     4    (0,4)(1,5)(2,6)(3,7)                A A A A
 *     5     2    (0,2)(1,3)(4,6)(5,7)                A A A A
 *     6     1    (0,1)(2,3)(4,5)(6,7)                A A A A
 *
 *  A == ascending (the lower index of the pair receives the minimum),
 *  D == descending (the lower index receives the maximum).
 *
 *  Primitive used by stages 1,2,3,5,6 ("cmp-split-broadcast" of a
 *  register against a lane-permuted copy of itself):
 *      vpermq $imm -> P, where P pairs up the lanes (0xB1 = lanes of
 *          each 128-bit half, 0x4E = the two 128-bit halves),
 *      vpcmpgtq  m = (X > P),
 *      vpblendvb LO = min of each pair in both lanes of the pair,
 *      vpblendvb HI = max of each pair in both lanes of the pair,
 *      vblendpd  imm -> assemble each pair as min/max according to the
 *          direction of its comparator (the ONLY place where the
 *          network direction is encoded; bit i set -> lane i gets HI).
 *
 *  Stage 4 is a plain cross-register compare/exchange: min goes to A,
 *  max goes to B.
 */

	.text
	.globl	sort8
	.type	sort8, @function

sort8:
	shr	$3, %rdi		/* %rdi = n/8 = number of groups   */
	jz	.Ldone			/* defensive: nothing to do        */

	.p2align 4
.Lloop:
	vmovdqu	(%rsi), %ymm0		/* A = a[0..3]                     */
	vmovdqu	32(%rsi), %ymm1		/* B = a[4..7]                     */

	/* ---------------- stage 1: dist 1 ------------------------ */
	/* pairs (0,1) A, (2,3) D inside A;  (4,5) A, (6,7) D inside B.
	 * blend imm: lane0=LO, lane1=HI, lane2=HI, lane3=LO  -> 0x06   */
	vpermq	$0xb1, %ymm0, %ymm2	/* P = [X1,X0,X3,X2]               */
	vpcmpgtq %ymm2, %ymm0, %ymm3	/* m = (X > P)                     */
	vpblendvb %ymm3, %ymm2, %ymm0, %ymm4	/* LO = min            */
	vpblendvb %ymm3, %ymm0, %ymm2, %ymm5	/* HI = max            */
	vblendpd $0x06, %ymm5, %ymm4, %ymm0	/* A: min,max,max,min  */

	vpermq	$0xb1, %ymm1, %ymm2
	vpcmpgtq %ymm2, %ymm1, %ymm3
	vpblendvb %ymm3, %ymm2, %ymm1, %ymm4
	vpblendvb %ymm3, %ymm1, %ymm2, %ymm5
	vblendpd $0x06, %ymm5, %ymm4, %ymm1

	/* ---------------- stage 2: dist 2 ------------------------ */
	/* A: (0,2),(1,3) ascending  -> lanes 2,3 take HI -> 0x0c       */
	vpermq	$0x4e, %ymm0, %ymm2	/* P = [X2,X3,X0,X1]               */
	vpcmpgtq %ymm2, %ymm0, %ymm3
	vpblendvb %ymm3, %ymm2, %ymm0, %ymm4
	vpblendvb %ymm3, %ymm0, %ymm2, %ymm5
	vblendpd $0x0c, %ymm5, %ymm4, %ymm0	/* A: min,min,max,max  */

	/* B: (4,6),(5,7) descending -> lanes 0,1 take HI -> 0x03       */
	vpermq	$0x4e, %ymm1, %ymm2
	vpcmpgtq %ymm2, %ymm1, %ymm3
	vpblendvb %ymm3, %ymm2, %ymm1, %ymm4
	vpblendvb %ymm3, %ymm1, %ymm2, %ymm5
	vblendpd $0x03, %ymm5, %ymm4, %ymm1	/* B: max,max,min,min  */

	/* ---------------- stage 3: dist 1 ------------------------ */
	/* A: (0,1),(2,3) ascending  -> lanes 1,3 take HI -> 0x0a       */
	vpermq	$0xb1, %ymm0, %ymm2
	vpcmpgtq %ymm2, %ymm0, %ymm3
	vpblendvb %ymm3, %ymm2, %ymm0, %ymm4
	vpblendvb %ymm3, %ymm0, %ymm2, %ymm5
	vblendpd $0x0a, %ymm5, %ymm4, %ymm0	/* A: min,max,min,max  */

	/* B: (4,5),(6,7) descending -> lanes 0,2 take HI -> 0x05       */
	vpermq	$0xb1, %ymm1, %ymm2
	vpcmpgtq %ymm2, %ymm1, %ymm3
	vpblendvb %ymm3, %ymm2, %ymm1, %ymm4
	vpblendvb %ymm3, %ymm1, %ymm2, %ymm5
	vblendpd $0x05, %ymm5, %ymm4, %ymm1	/* B: max,min,max,min  */

	/* ---------------- stage 4: dist 4 (cross) ---------------- */
	/* all four comparators ascending: minimums -> A, maximums -> B */
	vpcmpgtq %ymm1, %ymm0, %ymm3		/* m = (A > B)        */
	vpblendvb %ymm3, %ymm1, %ymm0, %ymm2	/* t  = min(A,B)      */
	vpblendvb %ymm3, %ymm0, %ymm1, %ymm1	/* B  = max(A,B)      */
	vmovdqa	%ymm2, %ymm0			/* A  = min(A,B)      */

	/* ---------------- stage 5: dist 2 ------------------------ */
	/* all comparators ascending: lanes 2,3 take HI -> 0x0c         */
	vpermq	$0x4e, %ymm0, %ymm2
	vpcmpgtq %ymm2, %ymm0, %ymm3
	vpblendvb %ymm3, %ymm2, %ymm0, %ymm4
	vpblendvb %ymm3, %ymm0, %ymm2, %ymm5
	vblendpd $0x0c, %ymm5, %ymm4, %ymm0

	vpermq	$0x4e, %ymm1, %ymm2
	vpcmpgtq %ymm2, %ymm1, %ymm3
	vpblendvb %ymm3, %ymm2, %ymm1, %ymm4
	vpblendvb %ymm3, %ymm1, %ymm2, %ymm5
	vblendpd $0x0c, %ymm5, %ymm4, %ymm1

	/* ---------------- stage 6: dist 1 ------------------------ */
	/* all comparators ascending: lanes 1,3 take HI -> 0x0a         */
	vpermq	$0xb1, %ymm0, %ymm2
	vpcmpgtq %ymm2, %ymm0, %ymm3
	vpblendvb %ymm3, %ymm2, %ymm0, %ymm4
	vpblendvb %ymm3, %ymm0, %ymm2, %ymm5
	vblendpd $0x0a, %ymm5, %ymm4, %ymm0	/* A ascending        */

	vpermq	$0xb1, %ymm1, %ymm2
	vpcmpgtq %ymm2, %ymm1, %ymm3
	vpblendvb %ymm3, %ymm2, %ymm1, %ymm4
	vpblendvb %ymm3, %ymm1, %ymm2, %ymm5
	vblendpd $0x0a, %ymm5, %ymm4, %ymm1	/* B ascending        */

	/* ---------------- store and advance --------------------- */
	vmovdqu	%ymm0, (%rsi)
	vmovdqu	%ymm1, 32(%rsi)

	addq	$64, %rsi		/* next group of 8 elements          */
	decq	%rdi
	jnz	.Lloop

.Ldone:
	vzeroupper
	ret

	.size	sort8, .-sort8

	.section	.note.GNU-stack,"",@progbits
