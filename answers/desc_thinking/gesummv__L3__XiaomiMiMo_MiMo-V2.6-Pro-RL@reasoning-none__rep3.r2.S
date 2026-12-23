	.text
	.code64
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	# Arguments (System V AMD64 ABI):
	# rdi = n
	# xmm0 = alpha
	# xmm1 = beta
	# rsi = A
	# rdx = B
	# rcx = tmp
	# r8  = x
	# r9  = y

	# Test for n <= 0
	testq	%rdi, %rdi
	jle	.end

	xorq	%r10, %r10		# i = 0

.loop_rows:
	# Initialize accumulators
	xorpd	%xmm2, %xmm2		# acc_A
	xorpd	%xmm3, %xmm3		# acc_B

	xorq	%r11, %r11		# j = 0

.loop_cols:
	# Calculate row index: i * n + j
	movq	%r10, %rax		# rax = i
	imulq	%rdi, %rax		# rax = i * n
	addq	%r11, %rax		# rax = i * n + j

	# Load A[i][j] and B[i][j]
	movsd	(%rsi, %rax, 8), %xmm4	# xmm4 = A[i][j]
	movsd	(%rdx, %rax, 8), %xmm5	# xmm5 = B[i][j]

	# Load x[j]
	movsd	(%r8, %r11, 8), %xmm6	# xmm6 = x[j]

	# Accumulate A * x
	mulsd	%xmm6, %xmm4
	addsd	%xmm4, %xmm2

	# Accumulate B * x
	mulsd	%xmm6, %xmm5
	addsd	%xmm5, %xmm3

	incq	%r11
	cmpq	%rdi, %r11
	jl	.loop_cols

	# Store intermediate result A*x into tmp[i]
	movsd	%xmm2, (%rcx, %r10, 8)

	# Calculate final result y[i]
	mulsd	%xmm0, %xmm2		# alpha * (A*x)
	mulsd	%xmm1, %xmm3		# beta * (B*x)
	addsd	%xmm3, %xmm2		# sum
	movsd	%xmm2, (%r9, %r10, 8)

	incq	%r10
	cmpq	%rdi, %r10
	jl	.loop_rows

.end:
	ret

	.size	gesummv, .-gesummv
	.section	.note.GNU-stack,"",@progbits
