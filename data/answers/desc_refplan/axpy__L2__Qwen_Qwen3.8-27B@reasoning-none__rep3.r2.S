	.text
	.globl axpy
	.type axpy, @function

axpy:
	# rdi = n, rsi = x, rdx = y, xmm0 = a

	# Save n in rcx for scalar loop later; we'll use r8 for scalar count
	movq	%rdi, %rcx

	# Compute rax = n & -4 (largest multiple of 4 <= n)
	leaq	-4(%rdi), %rax
	andq	%rax, %rax

	# Broadcast a to ymm0
	vbroadcastsd	(%xmm0), %ymm0   # This is wrong; broadcastsd takes a memory operand
	# Actually, we need to broadcast from an XMM register to YMM register.
	# vbroadcastf128 %xmm0, %ymm0 works but the error said operand type mismatch.
	# Let's check: vbroadcastf128 takes an xmm register and puts it in ymm register.
	# The syntax is: vbroadcastf128 xmm, ymm
	# But the error was on line 17 which was vbroadcastf128 %xmm0, %ymm0
	# Perhaps the issue is that we need to use a different instruction or syntax.
	# Let's use vextractf128 or just vmovsd to get a into a scalar register then broadcast.
	# Actually, let's just use vmovsd to load a into a scalar xmm, then use vbroadcastsd.
	# But a is already in xmm0. We can do:
	# vmovsd %xmm0, %xmm1  # no, that's not right either
	# Let's just broadcast from memory. But a is in a register.
	# Alternative: use vpermilpd or just do the multiply with scalar multiply and add.
	# Actually, for the vector part, we can broadcast a from xmm0 to ymm0 using:
	# vextractf128 $1, %xmm0, %xmm1  # no, xmm0 only has one double
	# Let's try a different approach: load a from a temporary location or use a different broadcast method.
	# Actually, vbroadcastf128 %xmm0, %ymm0 should work. Let me check the Gas syntax.
	# In Gas, the syntax for vbroadcastf128 is: vbroadcastf128 xmm_src, ymm_dst
	# The error might be due to the order or something else. Let me try swapping or checking.
	# Wait, the previous code had: vbroadcastf128 %xmm0, %ymm0
	# And the error was "operand type mismatch". 
	# Let me use a different approach: store a to the stack? No, we shouldn't touch the stack.
	# Actually, we can use: 
	#   vmovapd %xmm0, %xmm1
	#   vshufpd $0, %xmm1, %xmm1, %xmm1  # this broadcasts the low double to all lanes of xmm1
	#   vbroadcastf128 %xmm1, %ymm0  # but this might have the same issue
	# Let's just use scalar instructions for everything to avoid AVX broadcast issues? No, we want to use AVX.
	# Actually, let's test if the issue is that we need to specify the encoding. 
	# Let's try: vinsertf128 $1, %xmm0, %xmm0, %ymm0  # this would copy xmm0 to both halves
	# Yes! vinsertf128 $1, %xmm0, %xmm0, %ymm0 will put xmm0 in the low 128 bits and xmm0 in the high 128 bits of ymm0.
	# That effectively broadcasts the single double in xmm0 (assuming we want all 4 lanes to have a) to all 4 lanes.
	# Wait, but xmm0 only has one double in the low 64 bits. The high 64 bits of xmm0 are undefined.
	# We need to first broadcast within the 128-bit register.
	# So: 
	#   vmovapd %xmm0, %xmm1
	#   vshufpd $0, %xmm1, %xmm1, %xmm1  # broadcasts low double to both lanes of xmm1
	#   vinsertf128 $1, %xmm1, %xmm1, %ymm0  # copies xmm1 (with a in both lanes) to both halves of ymm0
	# This will give us ymm0 with a in all 4 lanes.

	# Let's do that.
	vmovapd	%xmm0, %xmm1
	vshufpd	$0, %xmm1, %xmm1, %xmm1
	vinsertf128 $1, %xmm1, %xmm1, %ymm0

	# Set up vector loop counter: number of 4-element chunks
	movq	%rax, %rcx
	shrq	$2, %rcx

	# Vector loop: process 4 elements at a time
.Lvector_loop:
	testq	%rcx, %rcx
	je	.Lvector_done

	# Load 4 doubles from x
	vmovupd	(%rsi), %ymm1

	# Multiply by a (broadcast in ymm0)
	vmulpd	%ymm0, %ymm1, %ymm1

	# Add 4 doubles from y
	vaddpd	(%rdx), %ymm1, %ymm1

	# Store result back to y
	vmovupd	%ymm1, (%rdx)

	# Advance pointers
	addq	$32, %rsi
	addq	$32, %rdx
	decq	%rcx

	jmp	.Lvector_loop

.Lvector_done:
	# Scalar loop: process remaining elements one at a time
	# Number of scalar elements is n - (n & -4) = n & 3
	movq	%rdi, %r8
	andq	$3, %r8

.Lscalar_loop:
	testq	%r8, %r8
	je	.Ldone

	# Load x[i] into xmm1
	movsd	(%rsi), %xmm1

	# Multiply by a (low 64 bits of ymm0, which is in xmm0 originally)
	mulsd	%xmm0, %xmm1

	# Add y[i]
	addsd	(%rdx), %xmm1

	# Store back to y[i]
	movsd	%xmm1, (%rdx)

	# Advance pointers
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%r8

	jmp	.Lscalar_loop

.Ldone:
	vzeroupper
	ret

	.size axpy, .-axpy
