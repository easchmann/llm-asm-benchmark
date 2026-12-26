	.text
	.globl	gesummv
gesummv:
	# Arguments (System V AMD64 ABI):
	# rdi = n
	# xmm0 = alpha
	# xmm1 = beta
	# rsi = A
	# rdx = B
	# rcx = tmp
	# r8 = x
	# r9 = y
	
	# We need to compute:
	# tmp = A * x * alpha
	# y = B * x * beta + tmp
	
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	
	# Save arguments
	mov	%rdi, %r12		# r12 = n
	movsd	%xmm0, -8(%rsp)		# save alpha on stack
	sub	$8, %rsp
	movsd	%xmm1, (%rsp)		# save beta on stack
	sub	$8, %rsp
	mov	%rsi, %r13		# r13 = A
	mov	%rdx, %r14		# r14 = B
	mov	%rcx, %r15		# r15 = tmp
	mov	%r8, %rbx		# rbx = x
	mov	%r9, %r10		# r10 = y
	
	xor	%r11, %r11		# r11 = i (row counter)
	
.Louter_loop:
	cmp	%r12, %r11
	jge	.Ldone
	
	# Compute tmp[i] = alpha * sum(A[i][j] * x[j])
	xorpd	%xmm2, %xmm2		# xmm2 = accumulator for A*x
	xor	%r8d, %r8d		# r8d = j (column counter)
	
.Linner_loop_a:
	cmp	%r12, %r8
	jge	.Lend_inner_a
	
	# A[i][j] at index i*n + j
	mov	%r11, %rax
	imul	%r12, %rax
	add	%r8, %rax
	movsd	(%r13, %rax, 8), %xmm3	# xmm3 = A[i][j]
	movsd	(%rbx, %r8, 8), %xmm4	# xmm4 = x[j]
	mulsd	%xmm4, %xmm3		# xmm3 = A[i][j] * x[j]
	addsd	%xmm3, %xmm2		# accumulate
	
	inc	%r8
	jmp	.Linner_loop_a
	
.Lend_inner_a:
	# Multiply by alpha and store in tmp[i]
	movsd	8(%rsp), %xmm0		# xmm0 = alpha
	mulsd	%xmm0, %xmm2
	movsd	%xmm2, (%r15, %r11, 8)	# tmp[i] = alpha * (A[i] * x)
	
	# Compute y[i] = beta * sum(B[i][j] * x[j]) + tmp[i]
	xorpd	%xmm2, %xmm2		# xmm2 = accumulator for B*x
	xor	%r8d, %r8d		# r8d = j (column counter)
	
.Linner_loop_b:
	cmp	%r12, %r8
	jge	.Lend_inner_b
	
	# B[i][j] at index i*n + j
	mov	%r11, %rax
	imul	%r12, %rax
	add	%r8, %rax
	movsd	(%r14, %rax, 8), %xmm3	# xmm3 = B[i][j]
	movsd	(%rbx, %r8, 8), %xmm4	# xmm4 = x[j]
	mulsd	%xmm4, %xmm3		# xmm3 = B[i][j] * x[j]
	addsd	%xmm3, %xmm2		# accumulate
	
	inc	%r8
	jmp	.Linner_loop_b
	
.Lend_inner_b:
	# Multiply by beta
	movsd	(%rsp), %xmm0		# xmm0 = beta
	mulsd	%xmm0, %xmm2
	
	# Add tmp[i]
	movsd	(%r15, %r11, 8), %xmm3	# xmm3 = tmp[i]
	addsd	%xmm3, %xmm2		# xmm2 = beta*(B[i]*x) + tmp[i]
	
	# Store in y[i]
	movsd	%xmm2, (%r10, %r11, 8)	# y[i] = result
	
	inc	%r11
	jmp	.Louter_loop
	
.Ldone:
	add	$16, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
