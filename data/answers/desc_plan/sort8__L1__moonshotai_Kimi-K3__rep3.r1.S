# sort8.S
#
# void sort8(long n, long *a)
#
# Sorts each consecutive group of 8 longs of a[0..n-1] into ascending
# order, in place. n is a positive multiple of 8.
#
# System V AMD64 ABI: rdi = n, rsi = a.
# Leaf function: no stack frame, no calls, no callee-saved registers used.
#
# Method: Batcher odd-even mergesort network for 8 elements (19
# compare-exchanges in 6 layers), implemented branch-free with AVX2.
#
#   Layer 1: (0,1)(2,3)(4,5)(6,7)
#   Layer 2: (0,2)(1,3)(4,6)(5,7)
#   Layer 3: (1,2)(5,6)
#   Layer 4: (0,4)(1,5)(2,6)(3,7)
#   Layer 5: (2,4)(3,5)
#   Layer 6: (1,2)(3,4)(5,6)
#
# Layout of one group: \A = elements 0..3 (qword lanes), \B = elements 4..7.
# Each compare-exchange puts the smaller value at the lower index, using
# vpcmpgtq (signed) + vpblendvb/vblendpd selection (no VPMINSQ in AVX2).
#
# Register use inside a group: A,B = data, T1..T4 = scratch.
# ymm14 = K23 = {0,0,-1,-1} (mask of lanes 2,3), ymm15 = K3 = {0,0,0,-1}.

	.text

# ---------------------------------------------------------------------------
# CE_ADJ X, T, M, LO, HI, PERM, SEL
#
# Compare-exchange adjacent-pair layer fully inside register X.  PERM is a
# vpermq immediate that places each element's partner in the same lane;
# SEL is the vblendpd immediate selecting, per lane, which of LO/HI keeps
# the final (ascending) result.
# ---------------------------------------------------------------------------
	.macro	CE_ADJ X, T, M, LO, HI, PERM, SEL
	vpermq		$\PERM, \X, \T		# partner element into each lane
	vpcmpgtq	\T, \X, \M		# M = X > T (signed, all-ones lanes)
	vpblendvb	\M, \T, \X, \LO		# LO = per-lane minimum (duplicated)
	vpblendvb	\M, \X, \T, \HI		# HI = per-lane maximum (duplicated)
	vblendpd	$\SEL, \HI, \LO, \X	# keep min at lower index, max at upper
	.endm

# ---------------------------------------------------------------------------
# SORT8 A, B, T1, T2, T3, T4
#
# Full 8-element sorting network on A (elements 0..3) and B (elements 4..7).
# Uses scratch T1..T4 and constants ymm14 (K23) / ymm15 (K3).
# ---------------------------------------------------------------------------
	.macro	SORT8 A, B, T1, T2, T3, T4
	# Layer 1: (0,1)(2,3) in A, (4,5)(6,7) in B
	CE_ADJ	\A, \T1, \T2, \T3, \T4, 0xB1, 0xA
	CE_ADJ	\B, \T1, \T2, \T3, \T4, 0xB1, 0xA
	# Layer 2: (0,2)(1,3) in A, (4,6)(5,7) in B
	CE_ADJ	\A, \T1, \T2, \T3, \T4, 0x4E, 0xC
	CE_ADJ	\B, \T1, \T2, \T3, \T4, 0x4E, 0xC
	# Layer 3: (1,2) in A, (5,6) in B
	CE_ADJ	\A, \T1, \T2, \T3, \T4, 0xD8, 0x4
	CE_ADJ	\B, \T1, \T2, \T3, \T4, 0xD8, 0x4
	# Layer 4: (0,4)(1,5)(2,6)(3,7) -- lanewise between A and B
	vpcmpgtq	\B, \A, \T2		# T2 = A > B
	vpblendvb	\T2, \B, \A, \T3	# T3 = lanewise min (old A)
	vpblendvb	\T2, \A, \B, \B		# B  = lanewise max (reads old A)
	vmovdqa		\T3, \A
	# Layer 5: (2,4)(3,5)
	vperm2i128	$0x01, \B, \B, \T1	# T1 = [e6 e7 e4 e5]
	vpcmpgtq	\T1, \A, \T2		# lanes 2,3: e2>e4, e3>e5
	vpand		%ymm14, \T2, \T2	# restrict mask to lanes 2,3
	vpblendvb	\T2, \A, \T1, \T3	# maxima at lanes 2,3 (old A)
	vpblendvb	\T2, \T1, \A, \A	# A: minima at indices 2,3
	vperm2i128	$0x01, \T3, \T3, \T4	# move maxima to lanes 0,1
	vblendpd	$0x3, \T4, \B, \B	# B: maxima at indices 4,5
	# Layer 6a: (1,2) in A, (5,6) in B
	CE_ADJ	\A, \T1, \T2, \T3, \T4, 0xD8, 0x4
	CE_ADJ	\B, \T1, \T2, \T3, \T4, 0xD8, 0x4
	# Layer 6b: (3,4)
	vpermq		$0x00, \B, \T1		# T1 = [e4 e4 e4 e4]
	vpcmpgtq	\T1, \A, \T2		# lane 3: e3 > e4
	vpand		%ymm15, \T2, \T2	# keep lane 3 only
	vpermq		$0x03, \A, \T3		# lane 0 = old e3 (before A is updated)
	vpermq		$0x03, \T2, \T4		# condition moved into lane 0
	vpblendvb	\T2, \T1, \A, \A	# index 3 = min(e3,e4)
	vpblendvb	\T4, \T3, \B, \B	# index 4 = max(e3,e4)
	.endm

# ---------------------------------------------------------------------------
# void sort8(long n, long *a)
#   rdi = n (positive multiple of 8), rsi = a
# ---------------------------------------------------------------------------
	.p2align 4
	.globl	sort8
	.type	sort8, @function
sort8:
	testq	%rdi, %rdi
	jle	.Ldone				# nothing to do if n <= 0
	movq	%rsi, %rax			# rax = cursor
	leaq	(%rsi,%rdi,8), %rcx		# rcx = end = a + n
	leaq	-128(%rcx), %rdx		# rdx = bound for 2-group loop
	vmovdqa	.LK23(%rip), %ymm14		# constants (out of the loop)
	vmovdqa	.LK3(%rip), %ymm15
	cmpq	%rdx, %rax
	ja	.Ltail				# < 2 groups: skip main loop

	.p2align 4
.Lloop2:					# two full groups per iteration
	vmovdqu	(%rax), %ymm0
	vmovdqu	32(%rax), %ymm1
	SORT8	%ymm0, %ymm1, %ymm2, %ymm3, %ymm4, %ymm5
	vmovdqu	%ymm0, (%rax)
	vmovdqu	%ymm1, 32(%rax)
	vmovdqu	64(%rax), %ymm6
	vmovdqu	96(%rax), %ymm7
	SORT8	%ymm6, %ymm7, %ymm8, %ymm9, %ymm10, %ymm11
	vmovdqu	%ymm6, 64(%rax)
	vmovdqu	%ymm7, 96(%rax)
	addq	$128, %rax
	cmpq	%rdx, %rax
	jbe	.Lloop2

.Ltail:						# 0 or 1 whole group remains
	cmpq	%rcx, %rax
	jae	.Ldone
	vmovdqu	(%rax), %ymm0
	vmovdqu	32(%rax), %ymm1
	SORT8	%ymm0, %ymm1, %ymm2, %ymm3, %ymm4, %ymm5
	vmovdqu	%ymm0, (%rax)
	vmovdqu	%ymm1, 32(%rax)
.Ldone:
	vzeroupper
	ret
	.size	sort8, .-sort8

# ---------------------------------------------------------------------------
	.section	.rodata
	.p2align 5
.LK23:	.quad	0, 0, -1, -1			# mask of qword lanes 2,3
.LK3:	.quad	0, 0, 0, -1			# mask of qword lane 3

	.section	.note.GNU-stack,"",@progbits
