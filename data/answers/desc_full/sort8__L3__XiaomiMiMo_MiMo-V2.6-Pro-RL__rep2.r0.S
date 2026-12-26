/*
 * void sort8(long n, long *a);
 *
 * Sorts every group of 8 consecutive longs of a[] into ascending
 * order, in place.  n is a positive multiple of 8.
 *
 * AVX2 / System V (n in %rdi, a in %rsi), GNU assembler, AT&T syntax.
 */

	.text

	/*
	 * MM_Q / MM_D compute per-lane min/max of two-element groups:
	 *   %ymm4 = mins (duplicated across a group)
	 *   %ymm5 = maxs (duplicated across a group)
	 * The shuffle immediate selects which lanes are paired.
	 * Registers %ymm2 (partner) and %ymm3 (mask) are clobbered.
	 */
	.macro MM_Q z, sh
		vpermq		$\sh, \z, %ymm2
		vpcmpgtq	%ymm2, \z, %ymm3	/* \z > partner ? */
		vpblendvb	%ymm3, %ymm2, \z, %ymm4	/* min */
		vpblendvb	%ymm3, \z, %ymm2, %ymm5	/* max */
	.endm

	.macro MM_D z, sh
		vpshufd		$\sh, \z, %ymm2
		vpcmpgtq	%ymm2, \z, %ymm3
		vpblendvb	%ymm3, %ymm2, \z, %ymm4	/* min */
		vpblendvb	%ymm3, \z, %ymm2, %ymm5	/* max */
	.endm

	/*
	 * SORT4 \z  : sort 4 x int64 in \z ascending
	 *   network: (0,2) (1,3) (0,1) (2,3) (1,2)
	 * \z must not be %ymm2..%ymm5.
	 */
	.macro SORT4 z
		MM_Q	\z, 0x4e		/* pairs (0,2) and (1,3) */
		vpblendd $0xf0, %ymm5, %ymm4, \z
		MM_D	\z, 0xb1		/* pairs (0,1) and (2,3) */
		vpblendd $0xcc, %ymm5, %ymm4, \z
		MM_Q	\z, 0xd8		/* pair   (1,2)          */
		vpblendd $0x30, %ymm5, %ymm4, \z
	.endm

	/*
	 * BITONIC4 \z : sort a bitonic 4 x int64 vector in \z ascending
	 *   network: (0,2) (1,3) (0,1) (2,3)
	 * \z must not be %ymm2..%ymm5.
	 */
	.macro BITONIC4 z
		MM_Q	\z, 0x4e
		vpblendd $0xf0, %ymm5, %ymm4, \z
		MM_D	\z, 0xb1
		vpblendd $0xcc, %ymm5, %ymm4, \z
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

	SORT4	%ymm0				/* ascending            */
	SORT4	%ymm1				/* ascending            */
	vpermq	$0x1b, %ymm1, %ymm1		/* ... now descending   */

	/* distance-4 compare/exchange: lo = min(%ymm0,%ymm1), hi = max */
	vpcmpgtq %ymm1, %ymm0, %ymm3		/* %ymm0 > %ymm1 ?      */
	vpblendvb %ymm3, %ymm1, %ymm0, %ymm6	/* lo  = min            */
	vpblendvb %ymm3, %ymm0, %ymm1, %ymm7	/* hi  = max            */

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
