	.text
	.globl	sort8
	.type	sort8, @function

#------------------------------------------------------------------
# void sort8(long n, long *a)
#   rdi = n  (n > 0, n % 8 == 0)
#   rsi = a
#
# Sorts every aligned run of 8 longs independently and in place.
#
# Method: process 4 groups (32 longs) at a time.  The 4 groups are
# transposed into "element-major" form so that ymm_k holds element k
# of all four groups:
#       ymm_k = [ g0.a_k , g1.a_k , g2.a_k , g3.a_k ]
# In this layout Batcher's odd-even merge sorting network for 8
# inputs (19 comparators, depth 6) is just 19 lane-wise signed
# min/max pairs with no shuffling at all.  Signed 64-bit min/max is
# synthesised from VPCMPGTQ + VBLENDVPD (AVX2, no AVX-512 needed).
#
# Groups are handled in blocks of 4.  For a trailing partial block
# of 1..3 groups, the final real group is loaded into the spare
# slots (always an in-bounds read) and only the real groups are
# written back.
#------------------------------------------------------------------

# CEX ri, rj : lane-wise compare-exchange, min -> ri, max -> rj.
# Clobbers ymm8, ymm9.  (Never invoked with ri or rj = ymm8/ymm9.)
.macro CEX ri, rj
	vpcmpgtq	\rj, \ri, %ymm8		# mask = (ri > rj) ? -1 : 0
	vblendvpd	%ymm8, \rj, \ri, %ymm9	# ymm9 = mask ? rj : ri = min
	vblendvpd	%ymm8, \ri, \rj, \rj	# rj   = mask ? ri : rj = max
	vmovdqa		%ymm9, \ri		# ri   = min
.endm

# NET8 : run the 19-comparator network on ymm0..ymm7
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

sort8:
	testq	%rdi, %rdi
	jle	.Lret

	pushq	%rbx

	movq	%rdi, %rcx
	shrq	$3, %rcx			# rcx = group count (>= 1)
	movq	%rsi, %rbx			# rbx = base pointer

.Louter:
	# ---- choose the four group pointers r8..r11 ----
	# group indices 0,1,2,3 relative to rbx, each clamped to rcx-1
	# so that a short tail re-reads the last real group.
	leaq	-1(%rcx), %rdi			# last valid relative index
	xorq	%rax, %rax			# idx 0
	movq	%rbx, %r8			# always valid

	movl	$1, %eax
	cmpq	%rdi, %rax
	cmovaq	%rdi, %rax
	leaq	(%rbx,%rax,8), %r9
	leaq	(%r9,%rax,8), %r9
	leaq	(%r9,%rax,8), %r9
	leaq	(%r9,%rax,8), %r9
	leaq	(%r9,%rax,8), %r9
	leaq	(%r9,%rax,8), %r9
	leaq	(%r9,%rax,8), %r9		# rbx + 64*idx1

	movl	$2, %eax
	cmpq	%rdi, %rax
	cmovaq	%rdi, %rax
	movq	%rax, %rsi
	shlq	$6, %rsi
	leaq	(%rbx,%rsi), %r10		# rbx + 64*idx2

	movl	$3, %eax
	cmpq	%rdi, %rax
	cmovaq	%rdi, %rax
	movq	%rax, %rsi
	shlq	$6, %rsi
	leaq	(%rbx,%rsi), %r11		# rbx + 64*idx3

	# ---- load ----
	vmovdqu	0(%r8),  %ymm0
	vmovdqu	32(%r8), %ymm1
	vmovdqu	0(%r9),  %ymm2
	vmovdqu	32(%r9), %ymm3
	vmovdqu	0(%r10), %ymm4
	vmovdqu	32(%r10),%ymm5
	vmovdqu	0(%r11), %ymm6
	vmovdqu	32(%r11),%ymm7

	# ---- transpose to element-major ----
	# first the low halves (elements 0..3) of the four groups
	vpunpcklqdq %ymm2, %ymm0, %ymm8
	vpunpckhqdq %ymm2, %ymm0, %ymm9
	vpunpcklqdq %ymm6, %ymm4, %ymm10
	vpunpckhqdq %ymm6, %ymm4, %ymm11
	vperm2i128 $0x20, %ymm10, %ymm8,  %ymm12	# E0
	vperm2i128 $0x20, %ymm11, %ymm9,  %ymm13	# E1
	vperm2i128 $0x31, %ymm10, %ymm8,  %ymm14	# E2
	vperm2i128 $0x31, %ymm11, %ymm9,  %ymm15	# E3
	# then the high halves (elements 4..7)
	vpunpcklqdq %ymm3, %ymm1, %ymm8
	vpunpckhqdq %ymm3, %ymm1, %ymm9
	vpunpcklqdq %ymm7, %ymm5, %ymm10
	vpunpckhqdq %ymm7, %ymm5, %ymm11
	vperm2i128 $0x20, %ymm10, %ymm8,  %ymm4		# E4
	vperm2i128 $0x20, %ymm11, %ymm9,  %ymm5		# E5
	vperm2i128 $0x31, %ymm10, %ymm8,  %ymm6		# E6
	vperm2i128 $0x31, %ymm11, %ymm9,  %ymm7		# E7
	vmovdqa	%ymm12, %ymm0
	vmovdqa	%ymm13, %ymm1
	vmovdqa	%ymm14, %ymm2
	vmovdqa	%ymm15, %ymm3

	# ---- sort ----
	NET8

	# ---- transpose back ----
	vpunpcklqdq %ymm1, %ymm0, %ymm8
	vpunpckhqdq %ymm1, %ymm0, %ymm9
	vpunpcklqdq %ymm3, %ymm2, %ymm10
	vpunpckhqdq %ymm3, %ymm2, %ymm11
	vperm2i128 $0x20, %ymm10, %ymm8,  %ymm12	# g0 lo
	vperm2i128 $0x20, %ymm11, %ymm9,  %ymm13	# g1 lo
	vperm2i128 $0x31, %ymm10, %ymm8,  %ymm14	# g2 lo
	vperm2i128 $0x31, %ymm11, %ymm9,  %ymm15	# g3 lo

	vpunpcklqdq %ymm5, %ymm4, %ymm8
	vpunpckhqdq %ymm5, %ymm4, %ymm9
	vpunpcklqdq %ymm7, %ymm6, %ymm10
	vpunpckhqdq %ymm7, %ymm6, %ymm11
	vperm2i128 $0x20, %ymm10, %ymm8,  %ymm0		# g0 hi
	vperm2i128 $0x20, %ymm11, %ymm9,  %ymm1		# g1 hi
	vperm2i128 $0x31, %ymm10, %ymm8,  %ymm2		# g2 hi
	vperm2i128 $0x31, %ymm11, %ymm9,  %ymm3		# g3 hi

	# ---- store only the real groups ----
	vmovdqu	%ymm12, 0(%rbx)
	vmovdqu	%ymm0,  32(%rbx)
	cmpq	$2, %rcx
	jb	.Ladvance
	vmovdqu	%ymm13, 64(%rbx)
	vmovdqu	%ymm1,  96(%rbx)
	cmpq	$3, %rcx
	jb	.Ladvance
	vmovdqu	%ymm14, 128(%rbx)
	vmovdqu	%ymm2,  160(%rbx)
	cmpq	$4, %rcx
	jb	.Ladvance
	vmovdqu	%ymm15, 192(%rbx)
	vmovdqu	%ymm3,  224(%rbx)

.Ladvance:
	cmpq	$4, %rcx
	jbe	.Lfinish
	subq	$4, %rcx
	addq	$256, %rbx
	jmp	.Louter

.Lfinish:
	popq	%rbx
.Lret:
	vzeroupper
	ret
	.size	sort8, .-sort8

	.section	.note.GNU-stack,"",@progbits
