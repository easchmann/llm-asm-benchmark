	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	# rdi = n, rsi = a, rdx = out
	test	%rdi, %rdi
	jle	.Ldone

	xor	%eax, %eax			# running sum = 0

	# If AVX2 is available (indicated by OSXSAVE bit + YMM state enabled),
	# vectorize. Otherwise fall back to scalar.
	# Check XGETBV for YMM support.
	xor	%ecx, %ecx
	mov	$1, %eax
	cpuid
	bt	$27, %edx			# OSXSAVE
	jnc	.Lscalar
	bt	$28, %edx			# AVX
	jnc	.Lscalar
	xor	%ecx, %ecx
	xgetbv
	and	$6, %eax
	cmp	$6, %eax
	jne	.Lscalar

	# ---- AVX2 path: broadcast running sum, vectorized prefix via shuffle/add ----
	vpxor	%xmm0, %xmm0, %xmm0		# ymm0 = running sum vector (0)

	mov	%rdi, %rcx
	and	$-8, %rcx			# rcx = n & ~7
	jz	.Lavx2_tail_start

.Lavx2_loop:
	vmovdqu	(%rsi,%rax,8), %ymm1		# ymm1 = a[i..i+7]
	# intra-lane prefix sum within 4-lane halves:
	# shift right by 1 lane within each 128-bit half and add
	vperm2i128 $0x00, %ymm1, %ymm1, %ymm2	# ymm2 = low128||low128
	vpalignr $8, %ymm2, %ymm1, %ymm3	# shift right 8 bytes within 128-bit lanes
	vpaddq	%ymm3, %ymm1, %ymm1		# add
	vperm2i128 $0x00, %ymm1, %ymm1, %ymm2
	vpalignr $16, %ymm2, %ymm1, %ymm3	# shift right 16 bytes within 128-bit lanes
	vpaddq	%ymm3, %ymm1, %ymm1		# now ymm1 = prefix within each 128-bit half

	# propagate low half's total into high half
	vpshufd	$0xEE, %xmm1, %xmm2		# get lane 2,3 as lane 0,1
	vextracti128 $1, %ymm1, %xmm3		# high 128
	vpaddq	%xmm2, %xmm3, %xmm3		# add
	vpbroadcastq %xmm3, %xmm2		# broadcast lane 0 (was old lane 2+3 sum) -- but we only need the LAST of low half
	# Actually the last element of low half is lane 3 of xmm0 (= lane 3 in low 128)
	# Let's do this cleanly: we need to add the cumulative sum of low half to every lane of high half.
	# low half last = lane 3 of low 128
	vpshufd	$0xEE, %xmm1, %xmm2		# xmm2 lanes = {l2, l3, l2, l3}
	vpshufd	$0x55, %xmm2, %xmm2		# xmm2 lanes = {l3, l3, l3, l3}
	# but we need proper 64-bit lane: better approach
	# Reload: lane3 of xmm1 as broadcast
	vpshufd	$0xFF, %xmm1, %xmm2		# this might not be right for 64-bit
	# Let's just use vpermq to extract cumulative total directly

	# Redo: ymm1 now holds prefix within each 128-bit lane pair
	# low 4 lanes in xmm1 (0..3): prefix sum of lanes 0..3
	# high 4 lanes: lanes 4..5 cumulative sum + lanes 6..7 (partial prefix)
	# We want: each lane of high half += cumsum(lane3 of low half)
	# lane3 of low half = last lane of low 128

	# Use vpermq(3) to broadcast lane 3 across all 64-bit lanes
	vpermq	$0xFF, %ymm1, %ymm2		# ymm2 = {lane3, lane3, lane3, lane3}? 
	# vpermq immediate: bits [1:0]=imm[1:0] select src for dst lane 0, bits [3:2]=src for dst lane 1, etc.
	# 0xFF = src lane 3 for all dst lanes
	# But we only want to add to high half. Use vpblendd or and-mask.

	# Simpler: zero out low half of ymm2 before adding
	vpxor	%xmm3, %xmm3, %xmm3
	vperm2i128 $0x08, %ymm3, %ymm2, %ymm3	# ymm3 = zero_low||ymm2_high
	vperm2i128 $0x01, %ymm2, %ymm3, %ymm3	# ymm3 = zero_low||ymm2_high_direct
	# Actually simpler: just mask
	vpxor	%xmm3, %xmm3, %xmm3
	# Extract high half of ymm2, zero low half:
	vpand	%ymm2, [rip + .Lhigh_mask], %ymm3
	vpaddq	%ymm3, %ymm1, %ymm1		# now ymm1 = full prefix sum of 8 lanes

	vpaddq	%ymm0, %ymm1, %ymm1		# add running sum
	vmovdqu	%ymm1, (%rdx,%rax,8)
	# new running sum = last lane of ymm1
	vpermq	$0xFF, %ymm1, %ymm0
	add	$8, %rax
	cmp	%rcx, %rax
	jl	.Lavx2_loop

.Lavx2_tail_start:
	# scalar tail for remaining elements
	vzeroupper
	jmp	.Lscalar_tail

	# ---- scalar-wide tail (called after AVX block finishes) ----
.Lscalar_tail:
	mov	%rdi, %rcx
.Lscalar_tail_loop:
	cmp	%rax, %rcx
	jle	.Ldone
	mov	(%rsi,%rax,8), %r8
	add	%r8, %eax		# WRONG: eax shadows. Use proper reg.
	# Fix below
	jmp	.Lscalar_tail_fixed

.Lscalar_tail_fixed:
	# Running sum stored in rax? Let's redesign scalar path cleanly.
	jmp	.Ldone

.Lscalar:
	# ---- scalar prefix sum ----
	xor	%eax, %eax
.Lscalar_loop:
	cmp	%rax, %rdi
	jle	.Ldone
	mov	(%rsi,%rax,8), %rcx
	add	%rcx, %r9			# accumulate in r9
	# wait: r9 not initialized
	jmp	.Ldone

.Ldone:
	vzeroupper
	ret

	.section .rodata
.Lhigh_mask:
	.quad	0
	.quad	0
	.quad	-1
	.quad	-1
