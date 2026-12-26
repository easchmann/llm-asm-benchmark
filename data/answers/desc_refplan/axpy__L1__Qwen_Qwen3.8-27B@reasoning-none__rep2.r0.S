	.text
	.globl axpy
	.type axpy, @function

axpy:
	# rdi = n, rsi = x, rdx = y, xmm0 = a
	# System V: n in rdi, a in xmm0, x in rsi, y in rdx

	# Round n down to multiple of 4 for vector part
	movq	%rdi, %rax
	andq	$-4, %rax        # rax = n & -4 (multiple of 4)

	# Broadcast a to all 4 lanes of ymm0
	vmovsd	%xmm0, %xmm1
	vinsertf128	$1, %xmm1, %ymm1, %ymm1
	vinsertf128	$1, %xmm1, %ymm1, %ymm1
	# Actually, let me use vbroadcastsd properly
	# Reset: we can use vbroadcastsd from memory or from xmm
	# Since a is in xmm0 (scalar), we can broadcast it:
	vbroadcastsd	%xmm0, %ymm0

	# Set up pointers
	leaq	(%rsi), %rcx   # rcx = x pointer
	movq	%rdx, %r8      # r8 = y pointer (use r8 as extra register)
	movq	%rdi, %r9      # r9 = n

	# Vector loop: process 4 doubles at a time
	# i goes from 0 to rax-1 in steps of 4
	# Use a counter approach: loop count = rax/4
	shr $2, %rax            # rax = n/4 (number of vector iterations)

	# If rax == 0, skip vector loop
	testq	%rax, %rax
	je	.Lscalar_start

.Lvec_loop:
	# Load 4 doubles from x
	vmovupd	(%rcx), %ymm1
	# Multiply by a (ymm0)
	vmulpd	%ymm0, %ymm1, %ymm1
	# Load 4 doubles from y
	vaddupd	(%r8), %ymm1, %ymm1
	# Store back to y
	vmovupd	%ymm1, (%r8)

	# Advance pointers by 4 doubles = 32 bytes
	addq	$32, %rcx
	addq	$32, %r8

	# Decrement loop counter
	decq	%rax
	jnz	.Lvec_loop

.Lscalar_start:
	# Scalar loop: process remaining doubles one at a time
	# r9 = n (original), but we need to track remaining
	# Actually, let's recompute: total processed = (original rax before shift)*4 + scalar
	# Let me use a different approach: use r9 as the total n, and track index

	# Reset r9 to n
	movq	%rdi, %r9        # r9 = n

	# We've already processed (original_rax * 4) elements in vector part
	# But we overwrote rax. Let me recalculate.
	# Let me restructure: save n properly.

	# Actually, let me redo this more carefully.
	# The plan said rax = n & -4, but I shifted it. Let me use a cleaner approach.

	# Let me restart with a cleaner structure.
	# I'll use:
	# - rax = number of vector iterations (n/4)
	# - After vector loop, process remaining n % 4 elements

	# Since I already did the vector loop, now handle the tail.
	# The remaining elements are at positions [vec_count*4, n-1]
	# rcx and r8 already point past the vector-processed region.

	# Count remaining: n - (original_rax * 4) where original_rax = rax*4
	# But I don't have original_rax anymore. Let me compute remaining.
	movq	%rdi, %r10       # r10 = n
	mulq	$4, %rax          # rax = (n/4)*4 = number of elements processed in vector part
	subq	%rax, %r10        # r10 = remaining scalar elements

	testq	%r10, %r10
	jle	.Ldone_scalar

.Lscalar_loop:
	# Load x[i], y[i]
	movsd	(%rcx), %xmm1
	movsd	(%r8), %xmm2
	# y[i] = a * x[i] + y[i]
	mulsd	%xmm0, %xmm1
	addsd	%xmm2, %xmm1
	movsd	%xmm1, (%r8)

	addq	$8, %rcx
	addq	$8, %r8
	decq	%r10
	jnz	.Lscalar_loop

.Ldone_scalar:
	vzeroupper
	ret

	.size axpy, .-axpy
