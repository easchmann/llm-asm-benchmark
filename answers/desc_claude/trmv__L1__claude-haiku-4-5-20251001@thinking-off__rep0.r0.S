	.text
	.globl trmv
	.type trmv, @function

trmv:
	# Arguments:
	# rdi = n (number of rows/columns)
	# rsi = L (pointer to matrix, row-major)
	# rdx = x (pointer to vector)
	# rcx = y (pointer to output vector)
	
	# Handle edge case: if n <= 0, return
	test	%rdi, %rdi
	jle	.Lend
	
	# We'll iterate through rows i from 0 to n-1
	xor	%r8, %r8		# i = 0
	
.Lrow_loop:
	cmp	%r8, %rdi
	jle	.Lend
	
	# For row i, compute y[i] = sum of L[i][j] * x[j] for j = 0 to i
	# Pointer to L[i][0] = L + i*n*8
	mov	%r8, %r9
	imul	%rdi, %r9		# r9 = i*n
	shl	$3, %r9			# r9 = i*n*8
	add	%rsi, %r9		# r9 = pointer to L[i][0]
	
	xorpd	%xmm0, %xmm0	# accumulator = 0.0
	xor	%r10, %r10		# j = 0
	
.Linner_loop:
	cmp	%r8, %r10
	jg	.Linner_end		# while j <= i
	
	# Load L[i][j] (which is at r9 + j*8)
	movsd	(%r9, %r10, 8), %xmm1
	
	# Load x[j] (which is at rdx + j*8)
	movsd	(%rdx, %r10, 8), %xmm2
	
	# Multiply and add to accumulator
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	
	inc	%r10
	jmp	.Linner_loop
	
.Linner_end:
	# Store y[i]
	movsd	%xmm0, (%rcx, %r8, 8)
	
	inc	%r8
	jmp	.Lrow_loop
	
.Lend:
	ret
	
	.size trmv, .-trmv
