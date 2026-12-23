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

	# Zero out the accumulator (all 4 lanes)
	pxor	%xmm0, %xmm0		# s = 0 (as packed double vector)

	# Main vectorized loop: process 4 doubles at a time
.Lmain_loop:
	cmpq	$4, %r8
	jl	.Ltail_loop		# if n < 4, go to tail

	# Load 4 doubles from x and y
	movups	(%rax), %xmm1
	movups	(%rcx), %xmm2

	# Multiply and accumulate
	mulpd	%xmm2, %xmm1
	addpd	%xmm1, %xmm0

	# Advance pointers and decrement counter
	addq	$32, %rax
	addq	$32, %rcx
	subq	$4, %r8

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
	# Reduce the 4 partial sums in xmm0 to a single scalar
	# xmm0 = {s0, s1, s2, s3}
	# We want s0 + s1 + s2 + s3

	# Step 1: Add upper half to lower half
	# Extract high 64 bits of xmm0 (which are s2 and s3) and add to low 64 bits (s0 and s1)
	# Use unpckhpd to interleave, or simply:
	# movapd to a temp, then add with a shifted version
	
	# Simpler approach using AVX/SSE2 compatible methods:
	# Create a copy of xmm0
	movapd	%xmm0, %xmm1
	
	# Shuffle xmm1 to bring s2 and s3 to the low positions
	# We want to add s0+s1 and s2+s3, then add those two results.
	# 
	# Alternative: 
	# 1. Add s2 to s0 and s3 to s1:
	#    We can do: movhpd xmm0, xmm1 -> xmm1 = {s2, s2} ? No.
	#    
	# Let's use the standard reduction:
	# 1. t1 = s0 + s1
	# 2. t2 = s2 + s3
	# 3. result = t1 + t2
	#
	# But since they're packed, let's do:
	# 1. Add the upper two to the lower two:
	#    xmm1 = {s2, s3} (extracted)
	#    xmm0 += xmm1 -> {s0+s2, s1+s3}
	# 2. Then add the two elements in xmm0:
	#    Extract the high element of {s0+s2, s1+s3} and add to low.

	# Extract high 64 bits of xmm0 into xmm1
	# movhpd xmm0, xmm1: copies high 64 bits of xmm0 to low 64 bits of xmm1
	# But wait, the syntax for movhpd is: movhpd src, dst
	# So: movhpd %xmm0, %xmm1 -> xmm1 low 64 = xmm0 high 64 = {s2, s3}
	
	movhpd	%xmm0, %xmm1		# xmm1[63:0] = {s2, s3}
	addpd	%xmm1, %xmm0		# xmm0 = {s0+s2, s1+s3, *, *}

	# Now xmm0 low 64 bits contain {s0+s2, s1+s3}
	# We need to add these two doubles together.
	# Extract the high double of the low 128 bits... 
	# Actually, xmm0[127:64] = s1+s3 (the second double in the 128-bit register)
	# xmm0[63:0] = s0+s2
	
	# Move the high double to a temp and add to the low double
	movhpd	%xmm0, %xmm1		# xmm1[63:0] = xmm0[127:64] = s1+s3
	addsd	%xmm1, %xmm0		# xmm0[63:0] = (s0+s2) + (s1+s3)

	# Now xmm0 contains the final result in its low 64 bits
	ret

	.size	dot, .-dot

	.section	.note.GNU-stack,"",@progbits
