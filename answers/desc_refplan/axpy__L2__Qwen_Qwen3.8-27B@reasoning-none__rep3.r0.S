	.text
	.globl axpy
	.type axpy, @function

axpy:
	# rdi = n, rsi = x, rdx = y, xmm0 = a
	# Save n in rcx
	movq	%rdi, %rcx
	
	# Compute rax = n & -4 (largest multiple of 4 <= n)
	movq	%rdi, %rax
	leaq	-1(%rax), %rax
	andq	%rax, %rax
	
	# Broadcast a to ymm0
	vbroadcasterupd	%xmm0, %ymm0
	
	# Set up loop indices
	# We'll use:
	#   rsi = x pointer (input, will be modified)
	#   rdx = y pointer (input/output, will be modified)
	#   rax = number of elements to process in vector loop (multiple of 4)
	#   rcx = total n (for scalar loop)
	
	# Vector loop: process 4 elements at a time
	# Use a counter in rbx for the number of 4-element chunks
	movq	%rax, %rbx
	shrl	$2, %rbx
	
.Lvector_loop:
	cmpq	$0, %rbx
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
	decq	%rbx
	
	jmp	.Lvector_loop

.Lvector_done:
	# Scalar loop: process remaining elements one at a time
	# rcx = n, we've processed (n & -4) elements, so remaining = n - (n & -4)
	# Actually, let's just use the original n and track how many we've done.
	# Better: use a counter for remaining scalar elements.
	# Let's use r8 as the index for scalar loop
	# Actually, let's just count down from the remainder.
	
	# The number of scalar elements is n - (n & -4) = n & 3
	# Let me compute this: mov n, compute n&3
	movq	%rcx, %r8
	andl	$3, %r8d
	
.Lscalar_loop:
	testq	%r8, %r8
	je	.Ldone
	
	# Load x[i] into xmm1
	movsd	(%rsi), %xmm1
	
	# Multiply by a (low 64 bits of ymm0)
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
