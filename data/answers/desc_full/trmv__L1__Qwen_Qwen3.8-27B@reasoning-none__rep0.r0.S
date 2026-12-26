	.text
	.globl trmv
	.type trmv, @function
trmv:
	# rdi = n
	# rsi = L
	# rdx = x
	# rcx = y
	movq	%rdi, %r8		# save n
	movq	$0, %r9		# i = 0
	jmp	.L1_loop_start

.L1_loop_start:
	cmpq	%r8, %r9		# if i >= n, done
	jae	.L1_done

	# For row i: y[i] = sum_{j=0..i} L[i*n + j] * x[j]
	# We compute dot product of x[0..i] with L[i*n .. i*n+i]
	# L row starts at L + i*n

	# Compute L row base address: L + i*n
	movq	%r9, %rax
	mulq	%r8			# rax = i * n
	movq	%rsi, %r10
	addq	%rax, %r10		# r10 = &L[i*n] = pointer to L row i

	# Now compute sum = 0
	# Use SSE2 for dot product of x[0..i] and Lrow[0..i]
	# Load x vector and L row vector

	# We'll do this with a simple loop using scalar or vector ops.
	# Let's use SSE2: accumulate in xmm0.
	movapd	%xmm0, %xmm0	# ymm0 = 0 (clear)

	movq	%r9, %r11		# r11 = i (upper bound, inclusive)
	# j goes from 0 to i
	movq	$0, %r12		# j = 0
	movq	%rdx, %r13		# r13 = x pointer

.L2_dot:
	cmpq	%r11, %r12
	ja	.L2_done
	# Load x[j]
	movsd	(%r13, %r12, 8), %xmm1
	# Load L[i][j] = Lrow[j]
	movsd	(%r10, %r12, 8), %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	incq	%r12
	jmp	.L2_dot

.L2_done:
	# Store to y[i]
	movq	%r9, %rax
	movsd	%xmm0, (%rcx, %rax, 8)

	incq	%r9
	jmp	.L1_loop_start

.L1_done:
	ret

	.size trmv, .-trmv
	.section .note.GNU-stack,"",@progbits
