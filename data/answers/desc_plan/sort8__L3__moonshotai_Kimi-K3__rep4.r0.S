# sort8(long n, long *a)
#
# Sorts each consecutive block of 8 signed 64-bit longs into ascending
# order, in place.  n is a positive multiple of 8.
#
# System V AMD64: rdi = n, rsi = a.
#
# Method: a fixed 22-comparator sorting network per 8-element group,
# branchless, executed in AVX2 registers.
#   ymm0 = elements 0..3, ymm1 = elements 4..7.
#   1) sort each half with the optimal 4-element network
#      (0,1)(2,3) -> (0,2)(1,3) -> (1,2)          [stages A,B,C]
#   2) bitonic merge: reverse the upper half, elementwise min/max
#      against the lower half -> 4 smallest (bitonic) / 4 largest (bitonic)
#   3) bitonic clean of each half: (0,2)(1,3) then (0,1)(2,3) [B then A]
#
# NOTE on the plan: vpminsq/vpmaxsq do NOT exist in AVX2 (64-bit min/max
# is AVX-512-only), so each comparator is done with
#     vpcmpgtq + vpxor(with a per-stage polarity constant) + vpblendvb
# which is exactly a signed compare-and-exchange of whole qwords.
# per stage:  s = (x > P) XOR K, result = s ? P : x ; lanes with K=0 keep
# min(x,P), lanes with K=all-ones keep max(x,P).
#
# Register use: ymm0/ymm1 data, ymm2 permute temp, ymm3/ymm4 merge
# outputs, ymm5 selector, ymm6/ymm7/ymm8 loop-invariant polarity
# constants (max-lane masks for stages A/B/C).  rcx = a + 8n (end).
# No callee-saved registers, no stack, no calls.

	.text
	.p2align	4
	.globl	sort8
	.type	sort8, @function
sort8:
	leaq	(%rsi,%rdi,8), %rcx	# rcx = a + 8*n = one-past-end pointer
	vmovdqu	.LKA(%rip), %ymm6	# stage A polarity: max on qword lanes 1,3
	vmovdqu	.LKB(%rip), %ymm7	# stage B polarity: max on qword lanes 2,3
	vmovdqu	.LKC(%rip), %ymm8	# stage C polarity: max on qword lane 2
	cmpq	%rsi, %rcx
	jbe	.Ldone			# empty range (also makes n==0 safe)

.Lgroup:
	vmovdqu	(%rsi), %ymm0		# x0..x3
	vmovdqu	32(%rsi), %ymm1		# x4..x7

	# ---- sort lower 4 (ymm0): stages A, B, C ----
	vpermq	$0xB1, %ymm0, %ymm2	# P = [x1,x0,x3,x2]   (0,1)(2,3)
	vpcmpgtq	%ymm2, %ymm0, %ymm5	# m = x > P (signed, per qword)
	vpxor	%ymm6, %ymm5, %ymm5	# s: min lanes 0,2 / max lanes 1,3
	vpblendvb	%ymm5, %ymm2, %ymm0, %ymm0

	vpermq	$0x4E, %ymm0, %ymm2	# P = [x2,x3,x0,x1]   (0,2)(1,3)
	vpcmpgtq	%ymm2, %ymm0, %ymm5
	vpxor	%ymm7, %ymm5, %ymm5	# min lanes 0,1 / max lanes 2,3
	vpblendvb	%ymm5, %ymm2, %ymm0, %ymm0

	vpermq	$0xD8, %ymm0, %ymm2	# P = [x0,x2,x1,x3]   (1,2)
	vpcmpgtq	%ymm2, %ymm0, %ymm5
	vpxor	%ymm8, %ymm5, %ymm5	# min lane 1 / max lane 2
	vpblendvb	%ymm5, %ymm2, %ymm0, %ymm0

	# ---- sort upper 4 (ymm1): stages A, B, C ----
	vpermq	$0xB1, %ymm1, %ymm2
	vpcmpgtq	%ymm2, %ymm1, %ymm5
	vpxor	%ymm6, %ymm5, %ymm5
	vpblendvb	%ymm5, %ymm2, %ymm1, %ymm1

	vpermq	$0x4E, %ymm1, %ymm2
	vpcmpgtq	%ymm2, %ymm1, %ymm5
	vpxor	%ymm7, %ymm5, %ymm5
	vpblendvb	%ymm5, %ymm2, %ymm1, %ymm1

	vpermq	$0xD8, %ymm1, %ymm2
	vpcmpgtq	%ymm2, %ymm1, %ymm5
	vpxor	%ymm8, %ymm5, %ymm5
	vpblendvb	%ymm5, %ymm2, %ymm1, %ymm1

	# ---- bitonic merge ----
	vpermq	$0x1B, %ymm1, %ymm2	# rev = [h3,h2,h1,h0]
	vpcmpgtq	%ymm2, %ymm0, %ymm5	# m = low > rev
	vpblendvb	%ymm5, %ymm2, %ymm0, %ymm3	# ymm3 = min: 4 smallest, bitonic
	vpblendvb	%ymm5, %ymm0, %ymm2, %ymm4	# ymm4 = max: 4 largest, bitonic

	# ---- clean ymm3: stage B then stage A ----
	vpermq	$0x4E, %ymm3, %ymm2
	vpcmpgtq	%ymm2, %ymm3, %ymm5
	vpxor	%ymm7, %ymm5, %ymm5
	vpblendvb	%ymm5, %ymm2, %ymm3, %ymm3

	vpermq	$0xB1, %ymm3, %ymm2
	vpcmpgtq	%ymm2, %ymm3, %ymm5
	vpxor	%ymm6, %ymm5, %ymm5
	vpblendvb	%ymm5, %ymm2, %ymm3, %ymm3

	# ---- clean ymm4: stage B then stage A ----
	vpermq	$0x4E, %ymm4, %ymm2
	vpcmpgtq	%ymm2, %ymm4, %ymm5
	vpxor	%ymm7, %ymm5, %ymm5
	vpblendvb	%ymm5, %ymm2, %ymm4, %ymm4

	vpermq	$0xB1, %ymm4, %ymm2
	vpcmpgtq	%ymm2, %ymm4, %ymm5
	vpxor	%ymm6, %ymm5, %ymm5
	vpblendvb	%ymm5, %ymm2, %ymm4, %ymm4

	vmovdqu	%ymm3, (%rsi)		# sorted elements 0..3
	vmovdqu	%ymm4, 32(%rsi)		# sorted elements 4..7
	addq	$64, %rsi
	cmpq	%rsi, %rcx
	ja	.Lgroup

.Ldone:
	vzeroupper			# avoid AVX->SSE transition penalty
	ret
	.size	sort8, .-sort8

# Polarity constants: a qword of all-ones marks a "take max" lane for the
# selector s = (x > P) ^ K (equivalent to plan's vpblendd masks
# 0xCC / 0xF0 / 0x30, expanded to one bit per byte for vpblendvb).
	.section	.rodata
	.p2align	5
.LKA:	.quad	0, -1, 0, -1	# stage A (0xCC): max on lanes 1,3
.LKB:	.quad	0, 0, -1, -1	# stage B (0xF0): max on lanes 2,3
.LKC:	.quad	0, 0, -1, 0	# stage C (0x30): max on lane 2

	.section	.note.GNU-stack,"",@progbits
