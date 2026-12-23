# ---------------------------------------------------------------------------
# sort8.S — sort groups of eight signed 64-bit integers in ascending order.
#
# void sort8(long n, long *a)   (System V AMD64, GNU as, AT&T syntax)
#
# n is a positive multiple of 8; each group a[8g..8g+7] is sorted in place.
#
# Method:
#   24-comparator bitonic sorting network, vectorized with AVX2 so that a
#   single instruction performs the same compare-exchange on 4 groups at
#   once (one group per 256-bit lane).
#
#   The 8 elements of one group are kept in 8 registers ymm0..ymm7, where
#   register k holds element (position) k of each of the 4 groups, one
#   group per lane.  Memory holds the data row-major (one group per row),
#   so the data is transposed in, sorted, and transposed back out.
#
#   A compare-exchange of lanes is done without branches:
#       c   = p > q                    (signed, per lane; vpcmpgtq)
#       xor = p ^ q
#       p'  = (p & ~c) | (q & c)       (the smaller value for ascending)
#       q'  = p' ^ xor                 (bitwise the other value, because
#                                       {min,max} == {p,q} lane-wise)
#
#   Main loop sorts 4 groups per iteration; the remainder (1..3 groups) is
#   handled afterwards: unused lanes are filled with zeros, take part in
#   the network harmlessly (lanes never mix), and are never stored back.
# ---------------------------------------------------------------------------
	.text
	.globl sort8
	.type sort8, @function

# CMPX p, q, d
#   Lane-wise signed 64-bit compare-exchange between ymm[p] and ymm[q].
#   d = 0: ascending  — min goes to ymm[p], max to ymm[q].
#   d = 1: descending — max goes to ymm[p], min to ymm[q].
#   Clobbers ymm8 (cmp mask), ymm9 (xor scratch), ymm10, ymm11.
.macro CMPX p, q, d
.if \d
	vpcmpgtq	%ymm\p, %ymm\q, %ymm8		# ymm8 = q > p (signed)
.else
	vpcmpgtq	%ymm\q, %ymm\p, %ymm8		# ymm8 = p > q (signed)
.endif
	vpxor		%ymm\q, %ymm\p, %ymm9		# ymm9 = p ^ q
	vpandn		%ymm8, %ymm\p, %ymm10		# p & ~c
	vpand		%ymm8, %ymm\q, %ymm11		# q & c
	vpor		%ymm11, %ymm10, %ymm\p		# ymm[p] = (p&~c)|(q&c)
	vpxor		%ymm\q, %ymm\p, %ymm\q		# ymm[q] = p' ^ (p^q)
.endm

# 24-comparator bitonic sorting network (ascending output).
# First: sort positions 0..3 ascending and 4..7 descending,
# then merge the two halves ascending.
.macro SORTNET
	CMPX 0, 1, 0
	CMPX 2, 3, 1
	CMPX 0, 2, 0
	CMPX 1, 3, 0
	CMPX 0, 1, 0
	CMPX 2, 3, 0
	CMPX 4, 5, 1
	CMPX 6, 7, 0
	CMPX 4, 6, 1
	CMPX 5, 7, 1
	CMPX 4, 5, 1
	CMPX 6, 7, 1
	CMPX 0, 4, 0
	CMPX 1, 5, 0
	CMPX 2, 6, 0
	CMPX 3, 7, 0
	CMPX 0, 2, 0
	CMPX 1, 3, 0
	CMPX 4, 6, 0
	CMPX 5, 7, 0
	CMPX 0, 1, 0
	CMPX 2, 3, 0
	CMPX 4, 5, 0
	CMPX 6, 7, 0
.endm

# TINL: rows ymm12..15 (row g = positions 0..3 of group g, lane order)
#       -> columns ymm0..3 (column k = element k of all 4 groups).
.macro TINL
	vpunpcklqdq	%ymm13, %ymm12, %ymm8		# [g0p0,g0p1 | g2p0,g2p1]
	vpunpckhqdq	%ymm13, %ymm12, %ymm9		# [g1p0,g1p1 | g3p0,g3p1]
	vpunpcklqdq	%ymm15, %ymm14, %ymm10		# [g0p2,g0p3 | g2p2,g2p3]
	vpunpckhqdq	%ymm15, %ymm14, %ymm11		# [g1p2,g1p3 | g3p2,g3p3]
	vinserti128	$1, %xmm10, %ymm8, %ymm0	# position 0 column
	vinserti128	$1, %xmm11, %ymm9, %ymm1	# position 1 column
	vperm2i128	$0x31, %ymm10, %ymm8, %ymm2	# position 2 column
	vperm2i128	$0x31, %ymm11, %ymm9, %ymm3	# position 3 column
.endm

# TINH: same, but produces the position 4..7 columns into ymm4..7.
.macro TINH
	vpunpcklqdq	%ymm13, %ymm12, %ymm8
	vpunpckhqdq	%ymm13, %ymm12, %ymm9
	vpunpcklqdq	%ymm15, %ymm14, %ymm10
	vpunpckhqdq	%ymm15, %ymm14, %ymm11
	vinserti128	$1, %xmm10, %ymm8, %ymm4
	vinserti128	$1, %xmm11, %ymm9, %ymm5
	vperm2i128	$0x31, %ymm10, %ymm8, %ymm6
	vperm2i128	$0x31, %ymm11, %ymm9, %ymm7
.endm

# TOUTL: columns ymm0..3 -> rows ymm12..15 (row g = sorted positions 0..3
#        of group g, ready to store to a+64g).
.macro TOUTL
	vpunpcklqdq	%ymm1, %ymm0, %ymm8
	vpunpckhqdq	%ymm1, %ymm0, %ymm9
	vpunpcklqdq	%ymm3, %ymm2, %ymm10
	vpunpckhqdq	%ymm3, %ymm2, %ymm11
	vperm2i128	$0x20, %ymm10, %ymm8, %ymm12	# group 0 low half
	vperm2i128	$0x20, %ymm11, %ymm9, %ymm13	# group 1 low half
	vperm2i128	$0x31, %ymm10, %ymm8, %ymm14	# group 2 low half
	vperm2i128	$0x31, %ymm11, %ymm9, %ymm15	# group 3 low half
.endm

# TOUTH: columns ymm4..7 -> rows ymm12..15 (group g high half).
.macro TOUTH
	vpunpcklqdq	%ymm5, %ymm4, %ymm8
	vpunpckhqdq	%ymm5, %ymm4, %ymm9
	vpunpcklqdq	%ymm7, %ymm6, %ymm10
	vpunpckhqdq	%ymm7, %ymm6, %ymm11
	vperm2i128	$0x20, %ymm10, %ymm8, %ymm12	# group 0 high half
	vperm2i128	$0x20, %ymm11, %ymm9, %ymm13	# group 1 high half
	vperm2i128	$0x31, %ymm10, %ymm8, %ymm14	# group 2 high half
	vperm2i128	$0x31, %ymm11, %ymm9, %ymm15	# group 3 high half
.endm

	.p2align 4
sort8:
	# %rdi = n, %rsi = a
	movq		%rsi, %rdx			# %rdx = current block base
	movq		%rdi, %rax
	shrq		$3, %rax			# %rax = number of groups (n/8)
	movq		%rax, %rcx
	shrq		$2, %rcx			# %rcx = number of 4-group blocks
	andq		$3, %rax			# %rax = remainder groups (0..3)

	testq		%rcx, %rcx
	jz		.Ltail

.Lloop:
	# positions 0..3 of the 4 groups (32 bytes at a+64g)
	vmovdqu		  0(%rdx), %ymm12
	vmovdqu		 64(%rdx), %ymm13
	vmovdqu		128(%rdx), %ymm14
	vmovdqu		192(%rdx), %ymm15
	TINL
	# positions 4..7 of the 4 groups (32 bytes at a+64g+32)
	vmovdqu		 32(%rdx), %ymm12
	vmovdqu		 96(%rdx), %ymm13
	vmovdqu		160(%rdx), %ymm14
	vmovdqu		224(%rdx), %ymm15
	TINH

	SORTNET

	# store positions 0..3
	TOUTL
	vmovdqu		%ymm12,   0(%rdx)
	vmovdqu		%ymm13,  64(%rdx)
	vmovdqu		%ymm14, 128(%rdx)
	vmovdqu		%ymm15, 192(%rdx)
	# store positions 4..7
	TOUTH
	vmovdqu		%ymm12,  32(%rdx)
	vmovdqu		%ymm13,  96(%rdx)
	vmovdqu		%ymm14, 160(%rdx)
	vmovdqu		%ymm15, 224(%rdx)

	addq		$256, %rdx
	decq		%rcx
	jnz		.Lloop

.Ltail:
	testq		%rax, %rax
	jz		.Ldone

	# Remainder block: groups 0..(rax-1) are real, the rest of the lanes
	# are zero-filled.  Lanes never mix in the network, so the phantom
	# groups sort among themselves and are simply never written back.
	vpxor		%ymm13, %ymm13, %ymm13
	vmovdqa		%ymm13, %ymm14
	vmovdqa		%ymm13, %ymm15
	vmovdqu		  0(%rdx), %ymm12
	cmpq		$1, %rax
	jle		1f
	vmovdqu		 64(%rdx), %ymm13
	cmpq		$2, %rax
	jle		1f
	vmovdqu		128(%rdx), %ymm14
1:
	TINL

	vpxor		%ymm13, %ymm13, %ymm13
	vmovdqa		%ymm13, %ymm14
	vmovdqa		%ymm13, %ymm15
	vmovdqu		 32(%rdx), %ymm12
	cmpq		$1, %rax
	jle		2f
	vmovdqu		 96(%rdx), %ymm13
	cmpq		$2, %rax
	jle		2f
	vmovdqu		160(%rdx), %ymm14
2:
	TINH

	SORTNET

	# store back only the rows belonging to real groups
	TOUTL
	vmovdqu		%ymm12,   0(%rdx)
	cmpq		$1, %rax
	jle		3f
	vmovdqu		%ymm13,  64(%rdx)
	cmpq		$2, %rax
	jle		3f
	vmovdqu		%ymm14, 128(%rdx)
3:
	TOUTH
	vmovdqu		%ymm12,  32(%rdx)
	cmpq		$1, %rax
	jle		4f
	vmovdqu		%ymm13,  96(%rdx)
	cmpq		$2, %rax
	jle		4f
	vmovdqu		%ymm14, 160(%rdx)
4:
.Ldone:
	ret

	.size sort8, .-sort8
