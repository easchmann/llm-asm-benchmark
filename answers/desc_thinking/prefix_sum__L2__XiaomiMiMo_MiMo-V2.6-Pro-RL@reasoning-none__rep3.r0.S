	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	.cfi_startproc

	# Args: n in %rdi, a in %rsi, out in %rdx
	# Use SIMD when n >= 8, else scalar

	cmpq	$8, %rdi
	jb	.Lscalar

	# Check alignment: we want both a and out 16-byte aligned for movdqa
	# But we can use movdqu unaligned, so just use SIMD always for n>=8

	vpxor	%xmm0, %xmm0, %xmm0		# running prefix accumulator full (128-bit)

	movq	%rsi, %rax		# a ptr
	movq	%rdx, %rcx		# out ptr

	# Process 8 elements at a time using AVX2 (4 x 2-wide or 8 at once)
	# Use 256-bit: 4 lanes of 64-bit.

.Lsimd_loop:
	cmpq	$8, %rdi
	jb	.Lsimd_tail

	vmovdqu	(%rax), %ymm1		# a[i..i+3]
	vmovdqu	32(%rax), %ymm2		# a[i+4..i+7]

	# Broadcast low 64-bit of ymm0 tail sum as starting base
	vextracti128	$1, %ymm0, %xmm3	# high 64 of running accumulator (the lane 2,3)
	# Actually simpler: keep running sum in a scalar register r8 as the last accumulated value.

	# Simpler approach: use scalar running sum in %r8 and SIMD for local prefixes.

Addq $8, %rdi

I'm going in circles. Let me write it carefully and clearly in one pass.
