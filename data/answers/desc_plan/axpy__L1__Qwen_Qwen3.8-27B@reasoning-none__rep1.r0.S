	.text
	.globl axpy
	.type axpy, @function
axpy:
	# %rdi = n, %xmm0 = a, %rsi = x, %rdx = y

	# Copy count to %rcx
	movq	%rdi, %rcx

	# Broadcast 'a' into %ymm2 for vector use
	vbroadcastsd	%xmm0, %ymm2

	# Vector main loop: process 4 doubles at a time
	# Check if we have at least 4 elements
	cmpq	$4, %rcx
	jb	scalar_start

vector_loop:
	# Load 4 doubles from x
	vmovupd	(%rsi), %ymm0
	# Load 4 doubles from y
	vmovupd	(%rdx), %ymm1
	# Multiply x by a
	vmulpd	%ymm2, %ymm0, %ymm0
	# Add to y
	vaddpd	%ymm0, %ymm1, %ymm1
	# Store back to y
	vmovupd	%ymm1, (%rdx)

	# Advance pointers by 32 bytes (4 doubles)
	addq	$32, %rsi
	addq	$32, %rdx

	# Decrement count by 4
	subq	$4, %rcx

	# Check if we have at least 4 more elements
	cmpq	$4, %rcx
	jae	vector_loop

scalar_start:
	# Scalar tail: process remaining elements one by one
	cmpq	$0, %rcx
	je	done

scalar_loop:
	# Load x[i]
	movsd	(%rsi), %xmm3
	# Multiply by a
	mulsd	%xmm0, %xmm3
	# Load y[i]
	movsd	(%rdx), %xmm4
	# Add
	addsd	%xmm3, %xmm4
	# Store y[i]
	movsd	%xmm4, (%rdx)

	# Advance pointers by 8 bytes
	addq	$8, %rsi
	addq	$8, %rdx

	# Decrement count
	decq	%rcx

	# Check if more elements
	cmpq	$0, %rcx
	jne	scalar_loop

done:
	ret
	.size axpy, .-axpy
