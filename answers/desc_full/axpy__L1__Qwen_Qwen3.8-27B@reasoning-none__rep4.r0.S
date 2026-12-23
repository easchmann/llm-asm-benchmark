	.text
	.globl axpy
	.type axpy, @function
axpy:
	# Arguments:
	# rdi = n
	# xmm0 = a (double)
	# rsi = x
	# rdx = y

	movq	%rdi, %rcx		# rcx = n
	jmp	.Lcheck

.Lloop_body:
	# unrolled loop body, processing 1 element
	movsd	(%rsi), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	(%rdx), %xmm3
	addsd	%xmm2, %xmm3
	movsd	%xmm3, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rcx
	jnz	.Lloop_body
	ret

.Lcheck:
	cmpq	$1, %rcx
	jb	.Ldone
	cmpq	$2, %rcx
	jb	.Ltail1
	cmpq	$3, %rcx
	jb	.Ltail2

	# We have at least 4 elements. Use a loop with some unrolling.
	# Actually let's just do a simple loop for clarity, but we can
	# do 4-element unroll for better throughput.
	# For simplicity and correctness, I'll do a simple 1-element loop
	# but that's not optimal. Let me do a 4-way unrolled loop.

	# Save n in rcx
	# We'll process in chunks of 4 when possible.

	# Compute how many full groups of 4
	movq	%rcx, %rax
	shrq	$2, %rax		# rax = n / 4
	movq	%rcx, %r11		# save n in r11 for tail handling

	jmp	.Lunroll4_body

.Lunroll4_next:
.Lunroll4_body:
	# Process 4 elements at a time
	movsd	(%rsi), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	(%rdx), %xmm2
	addsd	%xmm1, %xmm2
	movsd	%xmm2, (%rdx)

	movsd	8(%rsi), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	8(%rdx), %xmm2
	addsd	%xmm1, %xmm2
	movsd	%xmm2, 8(%rdx)

	movsd	16(%rsi), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	16(%rdx), %xmm2
	addsd	%xmm1, %xmm2
	movsd	%xmm2, 16(%rdx)

	movsd	24(%rsi), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	24(%rdx), %xmm2
	addsd	%xmm1, %xmm2
	movsd	%xmm2, 24(%rdx)

	addq	$32, %rsi
	addq	$32, %rdx
	decq	%rax
	jnz	.Lunroll4_body

	# Now handle the remainder: n mod 4
	movq	%r11, %rcx
	andq	$3, %rcx		# rcx = n mod 4

	jmp	.Lremainder

.Ltail3:
	# 3 elements left
	movsd	(%rsi), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	(%rdx), %xmm2
	addsd	%xmm1, %xmm2
	movsd	%xmm2, (%rdx)
	movsd	8(%rsi), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	8(%rdx), %xmm2
	addsd	%xmm1, %xmm2
	movsd	%xmm2, 8(%rdx)
	movsd	16(%rsi), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	16(%rdx), %xmm2
	addsd	%xmm1, %xmm2
	movsd	%xmm2, 16(%rdx)
	ret

.Ltail2:
	# 2 elements left
	movsd	(%rsi), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	(%rdx), %xmm2
	addsd	%xmm1, %xmm2
	movsd	%xmm2, (%rdx)
	movsd	8(%rsi), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	8(%rdx), %xmm2
	addsd	%xmm1, %xmm2
	movsd	%xmm2, 8(%rdx)
	ret

.Ltail1:
	# 1 element left
	movsd	(%rsi), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	(%rdx), %xmm2
	addsd	%xmm1, %xmm2
	movsd	%xmm2, (%rdx)
	ret

.Lremainder:
	# rcx = n mod 4 (0 to 3)
	cmpq	$0, %rcx
	je	.Ldone
	cmpq	$1, %rcx
	je	.Ltail1
	cmpq	$2, %rcx
	je	.Ltail2
	# 3 elements
	jmp	.Ltail3

.Ldone:
	ret

	.size axpy, .-axpy
