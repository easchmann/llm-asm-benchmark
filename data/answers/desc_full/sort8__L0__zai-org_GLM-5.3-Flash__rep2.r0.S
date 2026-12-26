# sort8.S — in-place 8-element sorting network (AVX2) applied to every
# 8-qword chunk of the array. GNU assembler, AT&T syntax, System V ABI.
#
# void sort8(long n, long *a)
#
# Register plan (per chunk, vectors of 4 signed qwords):
#   %ymm10 = A = v0 v1 v2 v3        %ymm11 = B = v4 v5 v6 v7
#   %ymm12 = T (permuted operand)   %ymm13 = C (compare mask)
#   %ymm14 = MN (min vector)        %ymm15 = MX (max vector)
#
# vpcmpgtq gives all-ones per qword where the compare is true; the same
# data doubles as the byte-expansion mask for vpblendvb.  Cross-lane
# comparators are handled with vpermq + vpblendd patches.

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
	vmovdqu	(%rax), %ymm10		# A = v0 v1 v2 v3
	vmovdqu	32(%rax), %ymm11	# B = v4 v5 v6 v7

	# ---- Stage 1: (0,1) (2,3) | (4,5) (6,7) : adjacent pairs ----
	vpermq	$0xB1, %ymm10, %ymm12	# T = a1 a0 a3 a2
	vpcmpgtq %ymm12, %ymm10, %ymm13	# C = A > T
	vpblendvb %ymm13, %ymm10, %ymm12, %ymm14	# MN = min (duplicated per pair)
	vpblendvb %ymm13, %ymm12, %ymm10, %ymm15	# MX = max (duplicated per pair)
	vpblendd $0x51, %ymm14, %ymm15, %ymm10	# (MN, MX, MN, MX)

	vpermq	$0xB1, %ymm11, %ymm12
	vpcmpgtq %ymm12, %ymm11, %ymm13
	vpblendvb %ymm13, %ymm11, %ymm12, %ymm14
	vpblendvb %ymm13, %ymm12, %ymm11, %ymm15
	vpblendd $0x51, %ymm14, %ymm15, %ymm11

	# ---- Stage 2: (0,2) (1,3) | (4,6) (5,7) ----
	vpermq	$0x4E, %ymm10, %ymm12	# T = a2 a3 a0 a1
	vpcmpgtq %ymm12, %ymm10, %ymm13
	vpblendvb %ymm13, %ymm10, %ymm12, %ymm14
	vpblendvb %ymm13, %ymm12, %ymm10, %ymm15
	vpblendd $0x0F, %ymm14, %ymm15, %ymm10	# (MN, MN, MX, MX)

	vpermq	$0x4E, %ymm11, %ymm12
	vpcmpgtq %ymm12, %ymm11, %ymm13
	vpblendvb %ymm13, %ymm11, %ymm12, %ymm14
	vpblendvb %ymm13, %ymm12, %ymm11, %ymm15
	vpblendd $0x0F, %ymm14, %ymm15, %ymm11

	# ---- Stage 3: (1,2) | (5,6) ----
	vpermq	$0xD8, %ymm10, %ymm12	# T = a0 a2 a1 a3
	vpcmpgtq %ymm12, %ymm10, %ymm13
	vpblendvb %ymm13, %ymm10, %ymm12, %ymm14
	vpblendvb %ymm13, %ymm12, %ymm10, %ymm15
	vpblendd $0x30, %ymm15, %ymm14, %ymm10	# (MN, MN, MX, MN)

	vpermq	$0xD8, %ymm11, %ymm12
	vpcmpgtq %ymm12, %ymm11, %ymm13
	vpblendvb %ymm13, %ymm11, %ymm12, %ymm14
	vpblendvb %ymm13, %ymm12, %ymm11, %ymm15
	vpblendd $0x30, %ymm15, %ymm14, %ymm11

	# ---- Stages 4+5 merged: (0,4) (3,7) (1,5) (2,6) ----
	# These four comparators touch disjoint A[i]/B[i] pairs whose inputs
	# are independent of each other, so the combined effect is exactly
	# A = elementwise min(A,B), B = elementwise max(A,B).
	vpcmpgtq %ymm11, %ymm10, %ymm13	# C = A > B
	vpblendvb %ymm13, %ymm11, %ymm10, %ymm12	# MX = max(A,B)
	vpblendvb %ymm13, %ymm10, %ymm11, %ymm10	# A  = min(A,B)
	vmovdqa	%ymm12, %ymm11		# B = max(A,B)

	# ---- Stage 6: (1,4) (3,6) : A.q1<->B.q0, A.q3<->B.q2 ----
	vpermq	$0xA0, %ymm11, %ymm12	# T = b0 b0 b2 b2
	vpcmpgtq %ymm12, %ymm10, %ymm13
	vpblendvb %ymm13, %ymm10, %ymm12, %ymm14	# MN.q1=min(v1,v4) MN.q3=min(v3,v6)
	vpblendvb %ymm13, %ymm12, %ymm10, %ymm15	# MX.q1=max(v1,v4) MX.q3=max(v3,v6)
	vpblendd $0xCC, %ymm14, %ymm10, %ymm10	# A: q1,q3 from MN
	vpermq	$0xF5, %ymm15, %ymm12	# T = MX1 MX1 MX3 MX3
	vpblendd $0x33, %ymm12, %ymm11, %ymm11	# B: q0,q2 from T

	# ---- Stage 7: (2,4) (3,5) : A.q2<->B.q0, A.q3<->B.q1 ----
	vpermq	$0x40, %ymm11, %ymm12	# T = b0 b0 b0 b1
	vpcmpgtq %ymm12, %ymm10, %ymm13
	vpblendvb %ymm13, %ymm10, %ymm12, %ymm14	# MN.q2=min(v2,v4) MN.q3=min(v3,v5)
	vpblendvb %ymm13, %ymm12, %ymm10, %ymm15	# MX.q2=max(v2,v4) MX.q3=max(v3,v5)
	vpblendd $0xF0, %ymm14, %ymm10, %ymm10	# A: q2,q3 from MN
	vpermq	$0x4E, %ymm15, %ymm12	# T = MX2 MX3 MX0 MX1
	vpblendd $0x0F, %ymm12, %ymm11, %ymm11	# B: q0,q1 from T

	# ---- Stage 8: (3,4) : A.q3<->B.q0 ----
	vpermq	$0x00, %ymm11, %ymm12	# T = b0 b0 b0 b0
	vpcmpgtq %ymm12, %ymm10, %ymm13
	vpblendvb %ymm13, %ymm10, %ymm12, %ymm14	# MN.q3=min(v3,v4)
	vpblendvb %ymm13, %ymm12, %ymm10, %ymm15	# MX.q3=max(v3,v4)
	vpblendd $0xC0, %ymm14, %ymm10, %ymm10	# A: q3 from MN
	vpermq	$0x93, %ymm15, %ymm12	# T = MX3 MX0 MX1 MX2
	vpblendd $0x03, %ymm12, %ymm11, %ymm11	# B: q0 from T

	vmovdqu	%ymm10, (%rax)
	vmovdqu	%ymm11, 32(%rax)
	addq	$64, %rax
	decq	%rcx
	jne	.Lchunk
.Ldone:
	ret
	.size	sort8, .-sort8
