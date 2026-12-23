/*
 * void sort8(long n, long *a);
 *
 * Sorts every group of 8 consecutive longs of a[] into ascending
 * order, in place.  n is a positive multiple of 8.
 *
 * AVX2 / System V (n in %rdi, a in %rsi), GNU assembler, AT&T syntax.
 *
 * Algorithm per 8-element block:
 *   - bitonic 8-sorter: sort low half ascending, high half descending,
 *     then a bitonic merge (distance-4 compare/exchange, then two
 *     4-element bitonic mergers).
 *   - Each sorting network works with min/max of pairs produced
 *     lane-wise by a shuffle + vpcmpgtq + vpblendvb, recombined with
 *     vpblendd masks.
 */

	.text

	/*
	 * MM_Q \z, sh : per-lane min/max of 64-bit lanes paired by
	 *   vpermq of \z with shuffle immediate \sh.
	 *	z2[i] = z[sh[i]]
	 *   %ymm4 = elementwise min of (z, z2)   (both lanes see the same min)
	 *   %ymm5 = elementwise max of (z, z2)
	 * Clobbers %ymm2 (partner) and %ymm3 (mask).
	 */
	.macro MM_Q z, sh
		vpermq		$\sh, \z, %ymm2
		vpcmpgtq	%ymm2, \z, %ymm3	/* mask = (\z > partner) */
		vpblendvb	%ymm3, %ymm2, \z, %ymm4	/* min */
		vpblendvb	%ymm3, \z, %ymm2, %ymm5	/* max */
	.endm

	/*
	 * MM_D \z, sh : same but the pairing is done inside each 128-bit
	 *   half with vpshufd.  sh must pair the two 64-bit lanes of a
	 *   128-bit half together, e.g. 0x4e -> pairs (0,1),(2,3).
	 */
	.macro MM_D z, sh
		vpshufd		$\sh, \z, %ymm2
		vpcmpgtq	%ymm2, \z, %ymm3	/* mask = (\z > partner) */
		vpblendvb	%ymm3, %ymm2, \z, %ymm4	/* min */
		vpblendvb	%ymm3, \z, %ymm2, \ymm5	/* max */
	.endm

	/*
	 * SORT4 \z : sort 4 x int64 in \z ascending
	 *   network: (0,2) (1,3) (0,1) (2,3) (1,2)
	 * \z must not be %ymm2..%ymm5.
	 */
	.macro SORT4 z
		MM_Q	\z, 0x4e		/* pairs (0,2), (1,3)  */
		vpblendd $0xf0, %ymm5, %ymm4, \z	/* min -> 0,1 / max -> 2,3 */
		MM_D	\z, 0x4e		/* pairs (0,1), (2,3)  */
		vpblendd $0xcc, %ymm5, %ymm4, \z	/* min -> 0,2 / max -> 1,3 */
		MM_Q	\z, 0xd8		/* pair   (1,2)        */
		vpblendd $0x30, %ymm5, %ymm4, \z	/* min -> 1 / max -> 2 */
	.endm

	/*
	 * BITONIC4 \z : sort a bitonic 4 x int64 vector in \z ascending
	 *   network: (0,2) (1,3) (0,1) (2,3)
	 * \z must not be %ymm2..%ymm5.
	 */
	.macro BITONIC4 z
		MM_Q	\z, 0x4e		/* pairs (0,2), (1,3)  */
		vpblendd $0xf0, %ymm5, %ymm4, \z	/* min -> 0,1 / max -> 2,3 */
		MM_D	\z, 0x4e		/* pairs (0,1), (2,3)  */
		vpblendd $0xcc, %ymm5, %ymm4, \z	/* min -> 0,2 / max -> 1,3 */
	.endm

	.p2align 4
	.globl	sort8
	.type	sort8, @function
sort8:
	testq	%rdi, %rdi
	jle	.Ldone

	movq	%rsi, %rax			/* cursor into a[]    */
	movq	%rdi, %rcx			/* remaining elements */

	.p2align 4
.Lloop:
	vmovdqu	(%rax), %ymm0			/* %ymm0 = a[0..3] */
	vmovdqu	32(%rax), %ymm1			/* %ymm1 = a[4..7] */

	SORT4	%ymm0				/* ascending  */
	SORT4	%ymm1				/* ascending  */
	vpermq	$0x1b, %ymm1, %ymm1		/* ... now descending */

	/* distance-4 compare/exchange: lo = min, hi = max */
	vpcmpgtq %ymm1, %ymm0, %ymm3		/* %ymm3 = (%ymm0 > %ymm1) */
	vpblendvb %ymm3, %ymm1, %ymm0, %ymm6	/* lo = min */
	vpblendvb %ymm3, %ymm0, %ymm1, %ymm7	/* hi = max */

	BITONIC4 %ymm6				/* both halves are bitonic */
	BITONIC4 %ymm7

	vmovdqu	%ymm6, (%rax)
	vmovdqu	%ymm7, 32(%rax)

	addq	$64, %rax
	subq	$8, %rcx
	jg	.Lloop

.Ldone:
	vzeroupper
	ret

	.size	sort8, .-sort8

	.section .note.GNU-stack,"",@progbits
