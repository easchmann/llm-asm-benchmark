	.text
	.globl	sort8
	.type	sort8, @function

#------------------------------------------------------------------
# void sort8(long n, long *a)
#   rdi = n  (n > 0, n % 8 == 0)
#   rsi = a
#
# Sorts every aligned run of 8 longs independently, in place.
#
# Method: 4 groups (32 longs) at a time.  The 4 groups are transposed
# into "element-major" form so that ymm_k holds element k of all four
# groups:
#       ymm_k = [ g0.a_k , g1.a_k , g2.a_k , g3.a_k ]
# In that layout Batcher's odd-even merge network for 8 inputs
# (19 comparators, depth 6) becomes 19 lane-wise signed min/max pairs
# with no shuffling at all.  Signed 64-bit min/max is synthesised
# from VPCMPGTQ + VBLENDVPD (AVX2; no AVX-512 used).
#
# A trailing block of 1..3 groups is copied into a 4-group stack
# buffer, sorted with the very same code, and copied back.  No
# out-of-bounds access and no clamped pointers.
#------------------------------------------------------------------

# CEX ri, rj : lane-wise compare-exchange, min -> ri, max -> rj.
# Clobbers ymm8, ymm9.  Never called with ri or rj = ymm8/ymm9.
.macro CEX ri, rj
	vpcmpgtq	\rj, \ri, %ymm8		# mask = (ri > rj) ? -1 : 0
	vblendvpd	%ymm8, \rj, \ri, %ymm9	# ymm9 = mask ? rj : ri = min
	vblendvpd	%ymm8, \ri, \rj, \rj	# rj   = mask ? ri : rj = max
	vmovdqa		%ymm9, \ri		# ri   = min
.endm

# Batcher odd-even merge sort, 8 inputs, 19 comparators.
.macro NET8
	CEX	%ymm0, %ymm1
	CEX	%ymm2, %ymm3
	CEX	%ymm4, %ymm5
	CEX	%ymm6, %ymm7

	CEX	%ymm0, %ymm2
	CEX	%ymm1, %ymm3
	CEX	%ymm4, %ymm6
	CEX	%ymm5, %ymm7

	CEX	%ymm1, %ymm2
	CEX	%ymm5, %ymm6

	CEX	%ymm0, %ymm4
	CEX	%ymm1, %ymm5
	CEX	%ymm2, %ymm6
	CEX	%ymm3, %ymm7

	CEX	%ymm2, %ymm4
	CEX	%ymm3, %ymm5

	CEX	%ymm1, %ymm2
	CEX	%ymm3, %ymm4
	CEX	%ymm5, %ymm6
.endm

# ---- sort 4 consecutive groups located at (reg) ----------------
# Loads 256 bytes from (reg), sorts each group, stores back.
# Clobbers ymm0..ymm15.
.macro SORT4 reg
	vmovdqu	0(\reg),   %ymm0		# g0 lo
	vmovdqu	32(\reg),  %ymm1		# g0 hi
	vmovdqu	64(\reg),  %ymm2		# g1 lo
	vmovdqu	96(\reg),  %ymm3		# g1 hi
	vmovdqu	128(\reg), %ymm4		# g2 lo
	vmovdqu	160(\reg), %ymm5		# g2 hi
	vmovdqu	192(\reg), %ymm6		# g3 lo
	vmovdqu	224(\reg), %ymm7		# g3 hi

	# ---- transpose to element-major ----
	# low halves: elements 0..3 of g0,g1,g2,g3
	vpunpcklqdq	%ymm2, %ymm0, %ymm8	# [a0,b0,a2,b2]
	vpunpckhqdq	%ymm2, %ymm0, %ymm9	# [a1,b1,a3,b3]
	vpunpcklqdq	%ymm6, %ymm4, %ymm10	# [c0,d0,c2,d2]
	vpunpckhqdq	%ymm6, %ymm4, %ymm11	# [c1,d1,c3,d3]
	vperm2i128	$0x20, %ymm10, %ymm8,  %ymm12	# E0
	vperm2i128	$0x20, %ymm11, %ymm9,  %ymm13	# E1
	vperm2i128	$0x31, %ymm10, %ymm8,  %ymm14	# E2
	vperm2i128	$0x31, %ymm11, %ymm9,  %ymm15	# E3
	# high halves: elements 4..7
	vpunpcklqdq	%ymm3, %ymm1, %ymm8
	vpunpckhqdq	%ymm3, %ymm1, %ymm9
	vpunpcklqdq	%ymm7, %ymm5, %ymm10
	vpunpckhqdq	%ymm7, %ymm5, %ymm11
	vperm2i128	$0x20, %ymm10, %ymm8,  %ymm4	# E4
	vperm2i128	$0x20, %ymm11, %ymm9,  %ymm5	# E5
	vperm2i128	$0x31, %ymm10, %ymm8,  %ymm6	# E6
	vperm2i128	$0x31, %ymm11, %ymm9,  %ymm7	# E7
	vmovdqa		%ymm12, %ymm0
	vmovdqa		%ymm13, %ymm1
	vmovdqa		%ymm14, %ymm2
	vmovdqa		%ymm15, %ymm3

	NET8

	# ---- transpose back (same involution) ----
	vpunpcklqdq	%ymm1, %ymm0, %ymm8
	vpunpckhqdq	%ymm1, %ymm0, %ymm9
	vpunpcklqdq	%ymm3, %ymm2, %ymm10
	vpunpckhqdq	%ymm3, %ymm2, %ymm11
	vperm2i128	$0x20, %ymm10, %ymm8,  %ymm12	# g0 lo
	vperm2i128	$0x20, %ymm11, %ymm9,  %ymm13	# g1 lo
	vperm2i128	$0x31, %ymm10, %ymm8,  %ymm14	# g2 lo
	vperm2i128	$0x31, %ymm11, %ymm9,  %ymm15	# g3 lo

	vpunpcklqdq	%ymm5, %ymm4, %ymm8
	vpunpckhqdq	%ymm5, %ymm4, %ymm9
	vpunpcklqdq	%ymm7, %ymm6, %ymm10
	vpunpckhqdq	%ymm7, %ymm6, %ymm11
	vperm2i128	$0x20, %ymm10, %ymm8,  %ymm0	# g0 hi
	vperm2i128	$0x20, %ymm11, %ymm9,  %ymm1	# g1 hi
	vperm2i128	$0x31, %ymm10, %ymm8,  %ymm2	# g2 hi
	vperm2i128	$0x31, %ymm11, %ymm9,  %ymm3	# g3 hi

	vmovdqu	%ymm12, 0(\reg)
	vmovdqu	%ymm0,  32(\reg)
	vmovdqu	%ymm13, 64(\reg)
	vmovdqu	%ymm1,  96(\reg)
	vmovdqu	%ymm14, 128(\reg)
	vmovdqu	%ymm2,  160(\reg)
	vmovdqu	%ymm15, 192(\reg)
	vmovdqu	%ymm3,  224(\reg)
.endm

sort8:
	testq	%rdi, %rdi
	jle	.Lret

	movq	%rdi, %rcx
	shrq	$3, %rcx			# rcx = number of groups (>= 1)
	movq	%rsi, %rdx			# rdx = running pointer

	cmpq	$4, %rcx
	jb	.Ltail

.Lloop4:
	SORT4	%rdx
	addq	$256, %rdx
	subq	$4, %rcx
	cmpq	$4, %rcx
	jae	.Lloop4

	testq	%rcx, %rcx
	jz	.Ldone

.Ltail:
	# 1..3 groups remain at (%rdx).  Copy them into a 256-byte
	# stack buffer (the unused slots keep whatever garbage; they
	# are sorted too but never written back), sort, copy back.
	subq	$280, %rsp
	movq	%rsp, %r8
	addq	$24, %r8
	andq	$-32, %r8			# 32-byte aligned buffer

	# zero-fill the buffer so the padding groups are well defined
	vpxor	%xmm0, %xmm0, %xmm0
	vmovdqa	%ymm0, 0(%r8)
	vmovdqa	%ymm0, 32(%r8)
	vmovdqa	%ymm0, 64(%r8)
	vmovdqa	%ymm0, 96(%r8)
	vmovdqa	%ymm0, 128(%r8)
	vmovdqa	%ymm0, 160(%r8)
	vmovdqa	%ymm0, 192(%r8)
	vmovdqa	%ymm0, 224(%r8)

	# copy rcx groups (64 bytes each) in
	movq	%rcx, %rax
	shlq	$6, %rax			# byte count
	xorq	%r9, %r9
.Lcpin:
	vmovdqu	0(%rdx,%r9), %ymm0
	vmovdqu	32(%rdx,%r9), %ymm1
	vmovdqa	%ymm0, 0(%r8,%r9)
	vmovdqa	%ymm1, 32(%r8,%r9)
	addq	$64, %r9
	cmpq	%rax, %r9
	jb	.Lcpin

	SORT4	%r8

	# copy rcx groups back out
	xorq	%r9, %r9
.Lcpout:
	vmovdqa	0(%r8,%r9), %ymm0
	vmovdqa	32(%r8,%r9), %ymm1
	vmovdqu	%ymm0, 0(%rdx,%r9)
	vmovdqu	%ymm1, 32(%rdx,%r9)
	addq	$64, %r9
	cmpq	%rax, %r9
	jb	.Lcpout

	addq	$280, %rsp

.Ldone:
.Lret:
	vzeroupper
	ret
	.size	sort8, .-sort8

	.section	.note.GNU-stack,"",@progbits
