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

	# Save callee-saved registers if used (good practice, though we might not need many)
	push	r10
	push	r11

	# Test for n <= 0 (though prompt says n >= 1, good to be safe)
	test	rdi, rdi
	jle	.end

	xor	r10d, r10d		# i = 0

.loop_rows:
	xorpd	xmm2, xmm2		# tmp[i] = 0.0
	xorpd	xmm3, xmm3		# y[i] = 0.0

	# Save n in r11 to use as counter or index
	mov	r11, rdi

	xor	r11d, r11d		# j = 0

.loop_cols:
	mov	rax, r10		# rax = i
	imul	rax, rdi		# rax = i * n
	add	rax, r11		# rax = i * n + j (row-major index)

	movsd	xmm4, [rsi + rax*8]	# A[i][j]
	mulsd	xmm4, [r8 + r11*8]	# * x[j]
	addsd	xmm2, xmm4		# acc A
	
	movsd	xmm5, [rdx + rax*8]	# B[i][j]
	mulsd	xmm5, [r8 + r11*8]	# * x[j]
	addsd	xmm3, xmm5		# acc B

	inc	r11
	cmp	r11, rdi
	jl	.loop_cols

	# Calculate final y[i] = alpha * tmp[i] + beta * y[i]
	# We store A*x into tmp[i] first as requested ("use tmp to hold intermediate")
	movsd	[rcx + r10*8], xmm2

	mulsd	xmm2, xmm0		# alpha * (A*x)
	mulsd	xmm3, xmm1		# beta * (B*x)
	addsd	xmm2, xmm3		# sum
	
	movsd	[r9 + r10*8], xmm2	# y[i] = result

	inc	r10
	cmp	r10, rdi
	jl	.loop_rows

.end:
	pop	r11
	pop	r10
	ret

	.size	gesummv, .-gesummv
	.section	.note.GNU-stack,"",@progbits
