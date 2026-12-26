# ---------------------------------------------------------------------------
# void sort8(long n, long *a)
#
# Every group of 8 consecutive longs is sorted (in place) with an AVX2
# sorting network.  One group fills two YMM registers:
#
#   ymm0 = lo = a[0..3]   (lanes 0..3)
#   ymm1 = hi = a[4..7]   (lanes 0..3)
#
# Batcher's bitonic network for 8 numbers:
#   1) sort a[0..3]  ascending    (5 comparators)
#   2) sort a[4..7]  descending   (5 comparators)
#   3) bitonic merge              (12 comparators)
#        (0,4)(1,5)(2,6)(3,7)
#        (0,2)(1,3)(4,6)(5,7)
#        (0,1)(2,3)(4,5)(6,7)
#
# A comparison/exchange of two lanes i,j inside one YMM register is
# realized as:
#        P = vpermq(swap i <-> j, X)
#        M = (X > P)                (64-bit signed, per lane)
#        loval = blend(M, P, X)     -> min(x_i,x_j) in lanes i and j
#        hival = blend(M, X, P)     -> max(x_i,x_j) in lanes i and j
#        X = blendd(loval / hival)  -> lane i and lane j get their value
# When the permutation swaps several disjoint pairs at once (as in a
# network stage), the same five instructions handle all of them; the
# constant "dsel" selects the lanes that must hold the larger value.
#
# The code uses no external calls and only caller-saved registers.
# ---------------------------------------------------------------------------

	.macro vcmp2 reg, perm, dsel
	vpermq	$\perm, %ymm\reg, %ymm2
	vpcmpgtq	%ymm2, %ymm\reg, %ymm3
	vpblendvb	%ymm3, %ymm2, %ymm\reg, %ymm4
	vpblendvb	%ymm3, %ymm\reg, %ymm2, %ymm5
	vpblendd	$\dsel, %ymm5, %ymm4, %ymm\reg
	.endm

	.text
	.globl	sort8
	.type	sort8, @function
	.p2align	4

sort8:
	test	%rdi, %rdi
	jle	.Lexit

.Lloop:
	vmovdqu	(%rsi), %ymm0			# lo = a[0..3]
	vmovdqu	32(%rsi), %ymm1			# hi = a[4..7]

	# ---- sort lo (a[0..3]) ascending -------------------------
	vcmp2	0, 0xB1, 0xCC			# (0,1) (2,3)  max -> lanes 1,3
	vcmp2	0, 0x4E, 0xF0			# (0,2) (1,3)  max -> lanes 2,3
	vcmp2	0, 0xD8, 0x30			# (1,2)        max -> lane 2

	# ---- sort hi (a[4..7]) descending ------------------------
	vcmp2	1, 0xB1, 0x33			# (4,5) (6,7)  max -> lanes 0,2
	vcmp2	1, 0x4E, 0x0F			# (4,6) (5,7)  max -> lanes 0,1
	vcmp2	1, 0xD8, 0x0C			# (5,6)        max -> lane 1

	# ---- bitonic merge, stage 1: (0,4)(1,5)(2,6)(3,7) --------
	#      min of each aligned lane pair goes to lo, max to hi
	vpcmpgtq	%ymm1, %ymm0, %ymm3		# mask = lo > hi
	vpblendvb	%ymm3, %ymm1, %ymm0, %ymm4	# mins
	vpblendvb	%ymm3, %ymm0, %ymm1, %ymm5	# maxs
	vmovdqa	%ymm4, %ymm0
	vmovdqa	%ymm5, %ymm1

	# ---- merge stages 2 and 3 --------------------------------
	vcmp2	0, 0x4E, 0xF0			# (0,2) (1,3)
	vcmp2	1, 0x4E, 0xF0			# (4,6) (5,7)
	vcmp2	0, 0xB1, 0xCC			# (0,1) (2,3)
	vcmp2	1, 0xB1, 0xCC			# (4,5) (6,7)

	vmovdqu	%ymm0, (%rsi)
	vmovdqu	%ymm1, 32(%rsi)
	add	$64, %rsi
	sub	$8, %rdi
	jnz	.Lloop

.Lexit:
	vzeroupper
	ret

	.size	sort8, .-sort8
