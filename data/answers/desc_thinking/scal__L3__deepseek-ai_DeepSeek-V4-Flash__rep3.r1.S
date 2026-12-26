	.globl scal
	.text
scal:
	# System V: rdi = n, xmm0 = a, rsi = x
	# n >= 1, x is array of doubles (8 bytes each)

	# Broadcast a into all lanes of ymm0 for vector operation
	vbroadcastsd	%xmm0, %ymm0

	# Check if n >= 4 to use vector path
	cmpq	$4, %rdi
	jl	.Lscalar_full

	# Vector loop: process 4 doubles at a time
	movq	%rdi, %rcx
	shrq	$2, %rcx		# number of 4-element blocks
	movq	%rsi, %rax		# keep original pointer

.Lvector_loop:
	vmovupd	(%rsi), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rsi)
	addq	$32, %rsi
	decq	%rcx
	jne	.Lvector_loop

	# Handle remainder (n % 4)
	movq	%rdi, %rcx
	andq	$3, %rcx
	testq	%rcx, %rcx
	je	.Ldone

.Lscalar_rem:
	# rsi already points to first remaining element
	movq	%rcx, %rdx		# count for remainder loop
.Lscalar_rem_loop:
	movsd	(%rsi), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, (%rsi)
	addq	$8, %rsi
	decq	%rdx
	jne	.Lscalar_rem_loop
	jmp	.Ldone

.Lscalar_full:
	# n < 4, just do scalar loop for all elements
	movq	%rdi, %rcx
.Lscalar_full_loop:
	movsd	(%rsi), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, (%rsi)
	addq	$8, %rsi
	decq	%rcx
	jne	.Lscalar_full_loop

.Ldone:
	ret

	.size	scal, .-scal
