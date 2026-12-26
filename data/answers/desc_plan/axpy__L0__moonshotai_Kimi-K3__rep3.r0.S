	.text
	.globl	axpy
	.type	axpy, @function
	.p2align 4
axpy:
	# Arguments (System V AMD64):
	#   %rdi  = n
	#   %xmm0 = a
	#   %rsi  = x
	#   %rdx  = y

	vbroadcastsd	%xmm0, %ymm4		# ymm4 = { a, a, a, a }, xmm0 kept intact

	movq	%rdi, %rcx
	shrq	$2, %rcx			# rcx = n / 4  (vector trip count)

	movq	%rdi, %rax
	andq	$3, %rax			# rax = n % 4  (scalar tail count)

	testq	%rcx, %rcx
	jz	.Ltail_check			# fewer than 4 elements: skip vector loop

	.p2align 4
.Lvec_loop:
	# One iteration: 4 doubles (32 bytes) from each array.
	vmovupd	(%rsi), %ymm5			# load x chunk
	vmovupd	(%rdx), %ymm6			# load y chunk (before overwriting y)
	vmulpd	%ymm4, %ymm5, %ymm5		# ymm5 = a * x
	vaddpd	%ymm6, %ymm5, %ymm5		# ymm5 = a * x + y
	vmovupd	%ymm5, (%rdx)			# store y chunk
	addq	$32, %rsi
	addq	$32, %rdx
	decq	%rcx
	jnz	.Lvec_loop

.Ltail_check:
	testq	%rax, %rax
	jz	.Ldone				# n was a multiple of 4

	.p2align 4
.Ltail_loop:
	# VEX-encoded scalar ops: no legacy SSE/AVX transition penalty.
	vmovsd	(%rsi), %xmm5			# load one double of x
	vmulsd	%xmm0, %xmm5, %xmm5		# * a (low lane of xmm0)
	vaddsd	(%rdx), %xmm5, %xmm5		# + one double of y
	vmovsd	%xmm5, (%rdx)			# store one double to y
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rax
	jnz	.Ltail_loop

.Ldone:
	vzeroupper				# clean YMM upper state for the caller
	ret

	.size	axpy, .-axpy
	.section .note.GNU-stack,"",@progbits
