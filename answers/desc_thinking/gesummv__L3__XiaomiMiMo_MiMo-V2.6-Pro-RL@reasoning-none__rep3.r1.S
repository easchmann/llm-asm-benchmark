	.text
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
	testq	rdi, rdi
	jle	.end

	xorl	r10d, r10d		# i = 0

.loop_rows:
	# Initialize accumulators
	xorpd	xmm2, xmm2		# acc_A
	xorpd	xmm3, xmm3		# acc_B

	xorl	r11d, r11d		# j = 0

.loop_cols:
	# Calculate row index: i * n + j
	movq	rax, r10		# rax = i
	imulq	rax, rdi		# rax = i * n
	addq	rax, r11		# rax = i * n + j

	# Load A[i][j] and B[i][j]
	movsd	xmm4, [rsi + rax*8]	# xmm4 = A[i][j]
	movsd	xmm5, [rdx + rax*8]	# xmm5 = B[i][j]

	# Load x[j]
	movsd	xmm6, [r8 + r11*8]	# xmm6 = x[j]

	# Accumulate A * x
	mulsd	xmm4, xmm6
	addsd	xmm2, xmm4

	# Accumulate B * x
	mulsd	xmm5, xmm6
	addsd	xmm3, xmm5

	incq	r11
	cmpq	r11, rdi
	jl	.loop_cols

	# Store intermediate result A*x into tmp[i]
	movsd	[rcx + r10*8], xmm2

	# Calculate final result y[i]
	mulsd	xmm2, xmm0		# alpha * (A*x)
	mulsd	xmm3, xmm1		# beta * (B*x)
	addsd	xmm2, xmm3		# sum
	movsd	[r9 + r10*8], xmm2

	incq	r10
	cmpq	r10, rdi
	jl	.loop_rows

.end:
	ret

	.size	gesummv, .-gesummv
	.section	.note.GNU-stack,"",@progbits
