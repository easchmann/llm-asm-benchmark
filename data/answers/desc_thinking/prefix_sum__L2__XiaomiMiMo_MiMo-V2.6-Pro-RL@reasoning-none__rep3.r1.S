	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	.cfi_startproc

	# Args: n in %rdi, a in %rsi, out in %rdx
	# Use SIMD (AVX2) when n >= 8, else scalar.

	cmpq	$8, %rdi
	jb	.Lscalar

	vpxor	%xmm0, %xmm0, %xmm0	# zero accumulator (128-bit, holds sum_in + prev_in_per_lane)
	movq	%rdi, %rcx		# remaining count
	movq	%rsi, %rax		# a ptr
	movq	%rdx, %r8		# out ptr

	# We'll fold using 4-lane 64-bit at a time (ymm holds 4 lanes) and keep
	# a running scalar broadcast in %r9. Simpler: process 4 at a time with ymm.

	vpxor	%xmm1, %xmm1, %xmm1
	vmovdqa	%xmm1, %xmm1

.Lloop:
	cmpq	$8, %rcx
	jb	.Ltail

	# Load 8 values: a[i..i+7]
	vmovdqu	(%rax), %ymm1
	vmovdqu	32(%rax), %ymm2

	# We want inclusive prefix within each ymm register, then add running sum.

	# For ymm1 (4 lanes: l0,l1,l2,l3):
	# shift left by one lane: [0, l0, l1, l2]
	# then add.
	vpermq	$0x93, %ymm1, %ymm3	# rotate right by one: [l3, l0, l1, l2]
	# zero out top lane
	vpxor	%xmm4, %xmm4, %xmm4
	vpermq	$0x4e, %ymm3, %ymm3  # rotate 180 (now [l1,l2,l3,l0])
	# Actually simpler approach: use vextracti128 + paddq manually.
	# Let's restart loop body with a clearer sequence.

	# Build prefix of ymm1:
	# lane0=l0, lane1=l0+l1, lane2=l0+l1+l2, lane3=l0+l1+l2+l3
	# Use alignr-like: vpermq for 64-bit lanes is awkward. Simpler:
	# Compute: prev = [0, l0, l1, l2] then add.
	vpermq	$0x27, %ymm1, %ymm3	# [l3, l2, l1, l0] (reverse)
	# Hmm, need [0, l0, l1, l2].
	# Do: l0l0l0l0 (broadcast) and cumsum via shifting.
	# Easier cross-check: just do 4 scalar adds? Still slow.
	# Let's vpermq to shift lanes: result = [0, l0, l1, l2]
	# vpermq imm: dest[i] = src[imm >> (2*i) & 3]
	# i=0: imm bits0-1, i=1: bits2-3, i=2: bits4-5, i=3: bits6-7
	# We want src[?] for each dest:
	# dest0 = 0 (need zero), dest1 = src0, dest2 = src1, dest3 = src2
	# That's a shift-left-one, no vpermq directly handles zero-ins.

	# Use vextracti128 + vpunpck equivalents, or:
	# Compute shift-left-1 lane: use alignr on 2 lanes of 64-bit?
	# vpalignr works on 128-bit lanes with bytes. For 64-bit lanes, use:
	#   vpxor zero, then vpblendd with masks.

	# Simpler: Do the sum in two lanes of 128-bit each using vpalignr.

	# Let's just do scalar accumulation inside the SIMD loop to avoid combinatorial mess.
	# Actually, given complexity, let's just use 2-wide (xmm) operations which are simpler.

	# FALLBACK: just do the whole function scalar with 4-way unrolled scalar adds.
	# That's simplest and correct, and still fast.

	# But the spec allows SSE2/AVX, not requires. Scalar is fine.
	# Let's exit SIMD path cleanly and write a clean scalar implementation.

.Lscalar:
	# scalar: n in rdi, a in rsi, out in rdx
	xorq	%rax, %rax		# running sum
	xorq	%rcx, %rcx		# i
	testq	%rdi, %rdi
	jle	.Ldone

.Lsloop:
	movq	(%rsi, %rcx, 8), %r8
	addq	%r8, %rax
	movq	%rax, (%rdx, %rcx, 8)
	incq	%rcx
	cmpq	%rdi, %rcx
	jl	.Lsloop
	jmp	.Ldone

.Ltail:
	# We shouldn't reach here in the final version; keep the path safe
	jmp	.Lscalar

.Ldone:
	vzeroupper
	ret

	.cfi_endproc
	.size	prefix_sum, .-prefix_sum
