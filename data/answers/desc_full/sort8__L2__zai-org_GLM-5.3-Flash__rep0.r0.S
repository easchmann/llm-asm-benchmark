# sort8(long n, long *a) -- sorts each consecutive group of 8 longs in place.
# GNU assembler, AT&T syntax, x86-64 System V. Uses AVX2 only (no AVX-512).
#
# Register usage per element vector (va = elements e0..e3, vb = elements e4..e7):
#   ymm0 = va, ymm1 = vb, ymm2 = permuted copy, ymm3 = elementwise min,
#   ymm4 = elementwise max, ymm5 = cross-stage temp, ymm6 = comparison mask,
#   ymm8..ymm13 = constant orientation masks for the bitonic network.
#
# A comparator between lanes (i,j) with min at lane i is implemented as:
#   perm  = swap lanes i,j of the vector
#   t     = (vector > perm)          (per 64-bit sign mask)
#   vmin  = t ? perm : vector        (elementwise min)
#   vmax  = t ? vector : perm        (elementwise max)
#   vector = orientation_mask ? vmax : vmin, with the 64-bit sign bits of
#            orientation_mask set exactly on the lanes that must receive vmax.

	.text
	.globl	sort8
	.type	sort8, @function
sort8:
	# end pointer: a + n elements * 8 bytes
	leaq	(%rsi,%rdi,8), %r8
	movq	%rsi, %rax

	# load orientation masks
	vmovdqa	.LmA1(%rip), %ymm8	# adjacent pairs, ascending:  min -> lanes 0,2
	vmovdqa	.LmA2(%rip), %ymm9	# gap-2 pairs,   ascending:  min -> lanes 0,1
	vmovdqa	.LmA3(%rip), %ymm10	# middle pair,   ascending:  min -> lane 1
	vmovdqa	.LmD1(%rip), %ymm11	# adjacent pairs, descending: max -> lanes 0,2
	vmovdqa	.LmD2(%rip), %ymm12	# gap-2 pairs,   descending: max -> lanes 0,1
	vmovdqa	.LmD3(%rip), %ymm13	# middle pair,   descending: max -> lane 1

.Lloop:
	vmovdqu	(%rax), %ymm0		# va = e0,e1,e2,e3
	vmovdqu	32(%rax), %ymm1		# vb = e4,e5,e6,e7

	# ---- Phase A: bitonic sort of va (e0..e3) ascending ----
	# level 1: comparators (0,1) and (2,3), min at lower index
	vpermq	$0xB1, %ymm0, %ymm2		# [1,0,3,2]
	vpcmpgtq %ymm2, %ymm0, %ymm6
	vblendvpd %ymm6, %ymm2, %ymm0, %ymm3	# elemwise min
	vblendvpd %ymm6, %ymm0, %ymm2, %ymm4	# elemwise max
	vblendvpd %ymm8, %ymm4, %ymm3, %ymm0	# min->lanes 0,2 ; max->lanes 1,3
	# level 2: comparators (0,2) and (1,3), min at lower index
	vpermq	$0x4E, %ymm0, %ymm2		# [2,3,0,1]
	vpcmpgtq %ymm2, %ymm0, %ymm6
	vblendvpd %ymm6, %ymm2, %ymm0, %ymm3
	vblendvpd %ymm6, %ymm0, %ymm2, %ymm4
	vblendvpd %ymm9, %ymm4, %ymm3, %ymm0	# min->lanes 0,1 ; max->lanes 2,3
	# level 3: comparator (1,2), min at lane 1
	vpermq	$0xD8, %ymm0, %ymm2		# [0,2,1,3]
	vpcmpgtq %ymm2, %ymm0, %ymm6
	vblendvpd %ymm6, %ymm2, %ymm0, %ymm3
	vblendvpd %ymm6, %ymm0, %ymm2, %ymm4
	vblendvpd %ymm10, %ymm4, %ymm3, %ymm0	# min->lane 1 ; max->lane 2

	# ---- Phase B: bitonic sort of vb (e4..e7) descending ----
	# level 1: comparators (4,5) and (6,7), max at lower index
	vpermq	$0xB1, %ymm1, %ymm2
	vpcmpgtq %ymm2, %ymm1, %ymm6
	vblendvpd %ymm6, %ymm2, %ymm1, %ymm3	# elemwise min
	vblendvpd %ymm6, %ymm1, %ymm2, %ymm4	# elemwise max
	vblendvpd %ymm11, %ymm4, %ymm3, %ymm1	# max->lanes 0,2 ; min->lanes 1,3
	# level 2: comparators (4,6) and (5,7), max at lower index
	vpermq	$0x4E, %ymm1, %ymm2
	vpcmpgtq %ymm2, %ymm1, %ymm6
	vblendvpd %ymm6, %ymm2, %ymm1, %ymm3
	vblendvpd %ymm6, %ymm1, %ymm2, %ymm4
	vblendvpd %ymm12, %ymm4, %ymm3, %ymm1	# max->lanes 0,1 ; min->lanes 2,3
	# level 3: comparator (5,6), max at lane 1
	vpermq	$0xD8, %ymm1, %ymm2		# [0,2,1,3]
	vpcmpgtq %ymm2, %ymm1, %ymm6
	vblendvpd %ymm6, %ymm2, %ymm1, %ymm3
	vblendvpd %ymm6, %ymm1, %ymm2, %ymm4
	vblendvpd %ymm13, %ymm4, %ymm3, %ymm1	# max->lane 1 ; min->lane 2

	# ---- Phase C: half-cleaner across the two halves ----
	# bitonic sequence (e0..e3 asc, e4..e7 desc): min(e_k,e_k+4) -> e_k,
	# max(e_k,e_k+4) -> e_k+4.  After this both halves hold bitonic data
	# and every element of the low half <= every element of the high half.
	vmovdqa	%ymm0, %ymm5
	vpcmpgtq %ymm1, %ymm5, %ymm6		# e_k > e_k+4 ?
	vblendvpd %ymm6, %ymm1, %ymm5, %ymm0	# va = min(va, vb)
	vblendvpd %ymm6, %ymm5, %ymm1, %ymm1	# vb = max(va, vb)

	# ---- Phase D: bitonic merges of the two halves (both ascending) ----
	# merge each half: gap-2 stage then adjacent stage
	vpermq	$0x4E, %ymm0, %ymm2
	vpcmpgtq %ymm2, %ymm0, %ymm6
	vblendvpd %ymm6, %ymm2, %ymm0, %ymm3
	vblendvpd %ymm6, %ymm0, %ymm2, %ymm4
	vblendvpd %ymm9, %ymm4, %ymm3, %ymm0

	vpermq	$0x4E, %ymm1, %ymm2
	vpcmpgtq %ymm2, %ymm1, %ymm6
	vblendvpd %ymm6, %ymm2, %ymm1, %ymm3
	vblendvpd %ymm6, %ymm1, %ymm2, %ymm4
	vblendvpd %ymm9, %ymm4, %ymm3, %ymm1

	# adjacent stage
	vpermq	$0xB1, %ymm0, %ymm2
	vpcmpgtq %ymm2, %ymm0, %ymm6
	vblendvpd %ymm6, %ymm2, %ymm0, %ymm3
	vblendvpd %ymm6, %ymm0, %ymm2, %ymm4
	vblendvpd %ymm8, %ymm4, %ymm3, %ymm0

	vpermq	$0xB1, %ymm1, %ymm2
	vpcmpgtq %ymm2, %ymm1, %ymm6
	vblendvpd %ymm6, %ymm2, %ymm1, %ymm3
	vblendvpd %ymm6, %ymm1, %ymm2, %ymm4
	vblendvpd %ymm8, %ymm4, %ymm3, %ymm1

	# store the sorted group
	vmovdqu	%ymm0, (%rax)			# e0..e3 ascending
	vmovdqu	%ymm1, 32(%rax)			# e4..e7 ascending
	addq	$64, %rax
	cmpq	%r8, %rax
	jb	.Lloop

	vzeroupper
	ret
	.size	sort8, . - sort8

	.section .rodata
	.align	32
# 64-bit orientation masks (bit63 of each qword = "take the max lane")
.LmA1:	.quad	0, -1, 0, -1	# adjacent, asc:   min->lanes 0,2 ; max->lanes 1,3
.LmA2:	.quad	0, 0, -1, -1	# gap-2, asc:      min->lanes 0,1 ; max->lanes 2,3
.LmA3:	.quad	0, 0, -1, 0	# middle pair, asc: min->lane 1  ; max->lane 2
.LmD1:	.quad	-1, 0, -1, 0	# adjacent, desc:  max->lanes 0,2 ; min->lanes 1,3
.LmD2:	.quad	-1, -1, 0, 0	# gap-2, desc:     max->lanes 0,1 ; min->lanes 2,3
.LmD3:	.quad	0, -1, 0, 0	# middle pair, desc: max->lane 1 ; min->lane 2
