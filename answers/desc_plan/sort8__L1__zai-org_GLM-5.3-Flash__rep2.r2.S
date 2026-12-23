#
# sort8(long n, long *a) -- x86-64, GNU/AT&T, System V ABI, AVX2 only.
#
# Sorts every group of 8 consecutive longs with an in-register bitonic
# network.  Per group:  YMM0 = elements 0..3, YMM1 = elements 4..7
# (qword lane i = element i).
#
# Comparator stages (all 8-element comparators are (x,y) with x<y):
#   S1: (0,1)↑ (2,3)↓  | (4,5)↓ (6,7)↑
#   S2: (0,2)↑ (1,3)↑  | (4,6)↓ (5,7)↓
#   S3: (0,1)↑ (2,3)↑  | (4,5)↓ (6,7)↓
#   M1: CE(i,i+4) all ascending, min -> YMM0 (cross-register)
#   M2: (0,2)↑ (1,3)↑ (4,6)↑ (5,7)↑
#   M3: (0,1)↑ (2,3)↑ (4,5)↑ (6,7)↑
#
# One intra-register stage (a 2-pair compare-exchange) for vector V:
#   T   = vpermq(V, pair-swap-imm)      partner view of V
#   t   = V ^ T
#   m   = (V > T) per qword             vpcmpgtq, full signed range
#   sel = m ^ K                         K: fixed per-stage lane pattern
#   w   = t & sel   (or t & ~sel via vpandn)
#   V   = V ^ w                          lanes linearized again
# K has ones in exactly the lanes whose selector must be ~m
# (ascending pair: odd-role lane; descending pair: even-role lane).
# Constants (ones at qword lanes):
#   .LcA {1,2}   [S1 X: asc(0,1)+desc(2,3); S1 Y via vpandn]
#   .LcB {2,3}   [S2/M2 all-asc;            S2 Y desc via vpandn]
#   .LcC {1,3}   [S3/M3 all-asc;            S3 Y desc via vpandn]

	.text
	.globl	sort8
	.type	sort8, @function
	.p2align 5
sort8:
	sarq	$3, %rdi		# %rdi = n/8 group count (n is a multiple of 8)
	vmovdqu	.LcA(%rip), %ymm6	# ones at qword lanes 1,2
	vmovdqu	.LcB(%rip), %ymm7	# ones at qword lanes 2,3
	vmovdqu	.LcC(%rip), %ymm8	# ones at qword lanes 1,3

.Lgroup_loop:
	vmovdqu	  (%rsi), %ymm0		# elements 0..3
	vmovdqu	 32(%rsi), %ymm1	# elements 4..7

	# ---- S1: X (0,1)asc (2,3)desc ; Y (0,1)desc (2,3)asc ----
	# X: sel = m ^ cA, w = t & sel
	vpermq	$0xB1, %ymm0, %ymm2
	vpxor	%ymm2, %ymm0, %ymm3
	vpcmpgtq %ymm2, %ymm0, %ymm4
	vpxor	%ymm6, %ymm4, %ymm4
	vpand	%ymm4, %ymm3, %ymm5
	vpxor	%ymm5, %ymm0, %ymm0
	# Y: sel = ~(m ^ cA), w = t & ~sel
	vpermq	$0xB1, %ymm1, %ymm2
	vpxor	%ymm2, %ymm1, %ymm3
	vpcmpgtq %ymm2, %ymm1, %ymm4
	vpxor	%ymm6, %ymm4, %ymm4
	vpandn	%ymm3, %ymm4, %ymm5
	vpxor	%ymm5, %ymm1, %ymm1

	# ---- S2: X (0,2)asc (1,3)asc ; Y (0,2)desc (1,3)desc ----
	# X: sel = m ^ cB
	vpermq	$0x4E, %ymm0, %ymm2
	vpxor	%ymm2, %ymm0, %ymm3
	vpcmpgtq %ymm2, %ymm0, %ymm4
	vpxor	%ymm7, %ymm4, %ymm4
	vpand	%ymm4, %ymm3, %ymm5
	vpxor	%ymm5, %ymm0, %ymm0
	# Y: sel = ~(m ^ cB)
	vpermq	$0x4E, %ymm1, %ymm2
	vpxor	%ymm2, %ymm1, %ymm3
	vpcmpgtq %ymm2, %ymm1, %ymm4
	vpxor	%ymm7, %ymm4, %ymm4
	vpandn	%ymm3, %ymm4, %ymm5
	vpxor	%ymm5, %ymm1, %ymm1

	# ---- S3: X (0,1)asc (2,3)asc ; Y (0,1)desc (2,3)desc ----
	# X: sel = m ^ cC
	vpermq	$0xB1, %ymm0, %ymm2
	vpxor	%ymm2, %ymm0, %ymm3
	vpcmpgtq %ymm2, %ymm0, %ymm4
	vpxor	%ymm8, %ymm4, %ymm4
	vpand	%ymm4, %ymm3, %ymm5
	vpxor	%ymm5, %ymm0, %ymm0
	# Y: sel = ~(m ^ cC)
	vpermq	$0xB1, %ymm1, %ymm2
	vpxor	%ymm2, %ymm1, %ymm3
	vpcmpgtq %ymm2, %ymm1, %ymm4
	vpxor	%ymm8, %ymm4, %ymm4
	vpandn	%ymm3, %ymm4, %ymm5
	vpxor	%ymm5, %ymm1, %ymm1

	# ---- M1: CE(i,i+4) ascending, lanes correspond directly ----
	# m = X > Y ; u = (X^Y) & m ; X' = X^u (minima) ; Y' = Y^u (maxima)
	vpcmpgtq %ymm1, %ymm0, %ymm4
	vpxor	%ymm1, %ymm0, %ymm3
	vpand	%ymm4, %ymm3, %ymm3
	vpxor	%ymm3, %ymm0, %ymm0
	vpxor	%ymm3, %ymm1, %ymm1

	# ---- M2: (0,2)asc (1,3)asc in both halves ----
	# X
	vpermq	$0x4E, %ymm0, %ymm2
	vpxor	%ymm2, %ymm0, %ymm3
	vpcmpgtq %ymm2, %ymm0, %ymm4
	vpxor	%ymm7, %ymm4, %ymm4
	vpand	%ymm4, %ymm3, %ymm5
	vpxor	%ymm5, %ymm0, %ymm0
	# Y
	vpermq	$0x4E, %ymm1, %ymm2
	vpxor	%ymm2, %ymm1, %ymm3
	vpcmpgtq %ymm2, %ymm1, %ymm4
	vpxor	%ymm7, %ymm4, %ymm4
	vpand	%ymm4, %ymm3, %ymm5
	vpxor	%ymm5, %ymm1, %ymm1

	# ---- M3: (0,1)asc (2,3)asc in both halves ----
	# X
	vpermq	$0xB1, %ymm0, %ymm2
	vpxor	%ymm2, %ymm0, %ymm3
	vpcmpgtq %ymm2, %ymm0, %ymm4
	vpxor	%ymm8, %ymm4, %ymm4
	vpand	%ymm4, %ymm3, %ymm5
	vpxor	%ymm5, %ymm0, %ymm0
	# Y
	vpermq	$0xB1, %ymm1, %ymm2
	vpxor	%ymm2, %ymm1, %ymm3
	vpcmpgtq %ymm2, %ymm1, %ymm4
	vpxor	%ymm8, %ymm4, %ymm4
	vpand	%ymm4, %ymm3, %ymm5
	vpxor	%ymm5, %ymm1, %ymm1

	# YMM0 = 4 smallest ascending, YMM1 = 4 largest ascending
	vmovdqu	%ymm0,   (%rsi)
	vmovdqu	%ymm1, 32(%rsi)
	addq	$64, %rsi
	decq	%rdi
	jne	.Lgroup_loop

	vzeroupper
	ret
	.size	sort8, .-sort8

	.section .rodata
	.p2align 3
.LcA:	.quad 0, -1, -1, 0		# ones at qword lanes 1,2
.LcB:	.quad 0, 0, -1, -1		# ones at qword lanes 2,3
.LcC:	.quad 0, -1, 0, -1		# ones at qword lanes 1,3
