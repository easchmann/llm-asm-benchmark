# sort8.S — in-place 8-element sorting network (Batcher, 19 comparators),
# applied with AVX2 to every 8-qword chunk of the array (n % 8 == 0).
# GNU assembler, AT&T syntax, System V ABI.
#
# void sort8(long n, long *a)
#
# Register plan (vectors of 4 signed qwords per chunk):
#   %ymm0 = A = v0 v1 v2 v3        %ymm1 = B = v4 v5 v6 v7
#   %ymm2 = T (permuted operand)   %ymm3 = C (compare mask)
#   %ymm4 = MN (min vector)        %ymm5 = MX (max vector)
#
# vpblendvb selects on the mask's per-byte MSB; vpcmpgtq yields all-ones /
# all-zeros qwords, so it doubles directly as the blend mask.
# vpblendd imm bit i set -> dword lane i comes from the third operand.
#
# Reference comparator batching (only pairwise-disjoint comparators are
# batched, so the result is identical to the sequential reference):
#   batch 1: (0,1)(2,3) | (4,5)(6,7)     within A and within B
#   batch 2: (0,2)(1,3) | (4,6)(5,7)
#   batch 3: (1,2) | (5,6)
#   batch 4: (0,4)(3,7)(1,5)(2,6)  -> elementwise min into A, max into B
#   batch 5: (1,4) A1<->B0, (3,6) A3<->B2
#   batch 6: (2,4) A2<->B0, (3,5) A3<->B1
#   batch 7: (3,4) A3<->B0

	.text
	.globl	sort8
	.type	sort8, @function
	.p2align 4
sort8:
	movq	%rsi, %rax		# %rax = a (roving chunk pointer)
	movq	%rdi, %rcx
	shrq	$3, %rcx		# number of 8-element chunks
	je	.Ldone

.Lchunk:
	vmovdqu	(%rax), %ymm0		# A = v0 v1 v2 v3
	vmovdqu	32(%rax), %ymm1		# B = v4 v5 v6 v7

	# ---- Batch 1: (0,1)(2,3) in A, (4,5)(6,7) in B : adjacent pairs ----
	vpermq	$0xB1, %ymm0, %ymm2	# T = a1 a0 a3 a2
	vpcmpgtq %ymm2, %ymm0, %ymm3	# C = A > T
	vpblendvb %ymm3, %ymm0, %ymm2, %ymm4	# MN = min (duplicated per pair)
	vpblendvb %ymm3, %ymm2, %ymm0, %ymm5	# MX = max (duplicated per pair)
	vpblendd $0xCC, %ymm4, %ymm5, %ymm0	# A = m0 M0 m2 M2

	vpermq	$0xB1, %ymm1, %ymm2
	vpcmpgtq %ymm2, %ymm1, %ymm3
	vpblendvb %ymm3, %ymm1, %ymm2, %ymm4
	vpblendvb %ymm3, %ymm2, %ymm1, %ymm5
	vpblendd $0xCC, %ymm4, %ymm5, %ymm1

	# ---- Batch 2: (0,2)(1,3) in A, (4,6)(5,7) in B ----
	vpermq	$0x4E, %ymm0, %ymm2	# T = a2 a3 a0 a1
	vpcmpgtq %ymm2, %ymm0, %ymm3
	vpblendvb %ymm3, %ymm0, %ymm2, %ymm4	# MN = (m02, m13, m02, m13)
	vpblendvb %ymm3, %ymm2, %ymm0, %ymm5	# MX = (M02, M13, M02, M13)
	vpblendd $0xF0, %ymm4, %ymm5, %ymm0	# A = m02 m13 M02 M13

	vpermq	$0x4E, %ymm1, %ymm2
	vpcmpgtq %ymm2, %ymm1, %ymm3
	vpblendvb %ymm3, %ymm1, %ymm2, %ymm4
	vpblendvb %ymm3, %ymm2, %ymm1, %ymm5
	vpblendd $0xF0, %ymm4, %ymm5, %ymm1

	# ---- Batch 3: (1,2) in A, (5,6) in B ----
	vpermq	$0xD8, %ymm0, %ymm2	# T = a0 a2 a1 a3
	vpcmpgtq %ymm2, %ymm0, %ymm3
	vpblendvb %ymm3, %ymm0, %ymm2, %ymm4	# MN = (a0, min12, min12, a3)
	vpblendvb %ymm3, %ymm2, %ymm0, %ymm5	# MX = (a0, max12, max12, a3)
	vpblendd $0x30, %ymm4, %ymm5, %ymm0	# A = a0 min12 max12 a3

	vpermq	$0xD8, %ymm1, %ymm2
	vpcmpgtq %ymm2, %ymm1, %ymm3
	vpblendvb %ymm3, %ymm1, %ymm2, %ymm4
	vpblendvb %ymm3, %ymm2, %ymm1, %ymm5
	vpblendd $0x30, %ymm4, %ymm5, %ymm1	# B fully sorted too now

	# ---- Batch 4: (0,4)(3,7)(1,5)(2,6) : A[i] <-> B[i], disjoint pairs ----
	# Combined effect: A = elementwise min(A,B), B = elementwise max(A,B).
	vpcmpgtq %ymm1, %ymm0, %ymm3	# C = A > B
	vpblendvb %ymm3, %ymm0, %ymm1, %ymm4	# MN = min(A,B)
	vpblendvb %ymm3, %ymm1, %ymm0, %ymm5	# MX = max(A,B)
	vmovdqa	%ymm4, %ymm0		# A = min
	vmovdqa	%ymm5, %ymm1		# B = max

	# ---- Batch 5: (1,4) : A1<->B0,  (3,6) : A3<->B2 ----
	vpermq	$0xA0, %ymm1, %ymm2	# T = b0 b0 b2 b2
	vpcmpgtq %ymm2, %ymm0, %ymm3	# C = A > T
	vpblendvb %ymm3, %ymm0, %ymm2, %ymm4	# MN = (a0, min(a1,b0), a2, min(a3,b2))
	vpblendvb %ymm3, %ymm2, %ymm0, %ymm5	# MX = (b0, max(a1,b0), b2, max(a3,b2))
	vmovdqa	%ymm4, %ymm0		# A = MN (lanes 0,2 are unaffected a-values)
	vpermq	$0xF5, %ymm5, %ymm2	# T = (MX1 MX1 MX3 MX3)
	vpblendd $0x33, %ymm1, %ymm2, %ymm1	# B: q0 <- max(a1,b0), q2 <- max(a3,b2)

	# ---- Batch 6: (2,4) : A2<->B0,  (3,5) : A3<->B1 ----
	vpermq	$0x44, %ymm1, %ymm2	# T = b0 b1 b0 b1
	vpcmpgtq %ymm2, %ymm0, %ymm3	# C = A > T
	vpblendvb %ymm3, %ymm0, %ymm2, %ymm4	# MN = (a0, a1, min(a2,b0), min(a3,b1))
	vpblendvb %ymm3, %ymm2, %ymm0, %ymm5	# MX = (b0, b1, max(a2,b0), max(a3,b1))
	vmovdqa	%ymm4, %ymm0		# A = MN
	vpermq	$0x2E, %ymm5, %ymm2	# T = (MX2 MX3 MX0 MX0)
	vpblendd $0x0F, %ymm1, %ymm2, %ymm1	# B: q0 <- max(a2,b0), q1 <- max(a3,b1)

	# ---- Batch 7: (3,4) : A3<->B0 ----
	vpermq	$0x00, %ymm1, %ymm2	# T = b0 b0 b0 b0
	vpcmpgtq %ymm2, %ymm0, %ymm3	# C = A > T
	vpblendvb %ymm3, %ymm0, %ymm2, %ymm4	# MN (lane 3 = min(a3,b0))
	vpblendvb %ymm3, %ymm2, %ymm0, %ymm5	# MX (lane 3 = max(a3,b0))
	vpblendd $0xC0, %ymm0, %ymm4, %ymm0	# A: q3 from MN
	vpermq	$0x03, %ymm5, %ymm2	# T = (MX3 MX0 MX1 MX2)
	vpblendd $0x03, %ymm1, %ymm2, %ymm1	# B: q0 <- max(a3,b0)

	vmovdqu	%ymm0, (%rax)
	vmovdqu	%ymm1, 32(%rax)
	addq	$64, %rax
	decq	%rcx
	jne	.Lchunk
	vzeroupper
.Ldone:
	ret
	.size	sort8, .-sort8

	.section .note.GNU-stack,"",@progbits
