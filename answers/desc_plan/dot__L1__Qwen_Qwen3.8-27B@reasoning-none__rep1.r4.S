	.file	"dot.S"
	.text
	.globl	dot
	.type	dot, @function

dot:
	# rdi = n
	# rsi = x
	# rdx = y

	# Set up working registers
	movq	%rsi, %rax		# rax = x pointer
	movq	%rdx, %rcx		# rcx = y pointer
	movq	%rdi, %r8		# r8 = n (remaining count)

	# Zero out the accumulator (2 double lanes in xmm0)
	pxor	%xmm0, %xmm0		# s = 0.0 (packed double vector)

	# Main vectorized loop: process 2 doubles at a time
.Lmain_loop:
	cmpq	$2, %r8
	jl	.Ltail_loop		# if remaining < 2, go to tail

	# Load 2 doubles from x and y
	movupd	(%rax), %xmm1
	movupd	(%rcx), %xmm2

	# Multiply and accumulate
	mulpd	%xmm2, %xmm1
	addpd	%xmm1, %xmm0

	# Advance pointers and decrement counter
	addq	$16, %rax
	addq	$16, %rcx
	subq	$2, %r8

	jmp	.Lmain_loop

.Ltail_loop:
	testq	%r8, %r8
	jz	.Lreduce		# if n == 0, go to reduce

	# Scalar tail: process one double at a time
	movsd	(%rax), %xmm1
	movsd	(%rcx), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	addq	$8, %rax
	addq	$8, %rcx
	decq	%r8
	jmp	.Ltail_loop

.Lreduce:
	# Reduce the 2 partial sums in xmm0 to a single scalar in xmm0
	# xmm0 = [s0, s1] where s0 is in bits [63:0] and s1 is in bits [127:64]
	# We want xmm0 = s0 + s1 in the low 64 bits

	# Copy xmm0 to xmm1
	movapd	%xmm0, %xmm1

	# Unpack and add:
	# We can use movhlps/movlhps or just do:
	# 1. Add the two elements: xmm1 = [s0, s1], xmm0 = [s0, s1]
	#    Use addpd after swapping? Or simpler:
	#    Just do: xmm1 = [s1, s1] and xmm0 = [s0, s0] then add low halves?
	#    Actually, simplest: use addpd with a shuffled version.
	#    Or even simpler: just do scalar adds on the two halves.
	#
	# Let's use: 
	#   haddpd is not available (SSE3), so do it manually.
	#   Step 1: Create a vector where both lanes are s0+s1.
	#   We can do: xmm1 = [s0, s1], then shufpd to swap, then add.
	#   shufpd $1 swaps the two 64-bit halves: [s0,s1] -> [s1,s0]
	#   Then addpd: [s0+s1, s1+s0] = [s0+s1, s0+s1]
	#   Then extract the low half.

	shufpd	$1, %xmm1, %xmm1	# xmm1 = [s1, s0]
	addpd	%xmm1, %xmm0		# xmm0 = [s0+s1, s1+s0] = [total, total]

	# Now extract the low 64 bits (the result) into a scalar
	# The result is in xmm0[63:0], which is already in the correct position for return.
	# But we need to make sure the high bits don't interfere. Since we're returning a double,
	# only the low 64 bits of xmm0 matter for the return value in the System V ABI.

	# Return: the result is in xmm0 (low 64 bits contain s0+s1)
	ret

	.size	dot, .-dot

	.section	.note.GNU-stack,"",@progbits
