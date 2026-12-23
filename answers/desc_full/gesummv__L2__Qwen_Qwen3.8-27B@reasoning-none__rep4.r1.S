	.file	"gesummv.S"
	.text
	.globl	gesummv
	.type	gesummv, @function

gesummv:
	# System V calling convention for x86-64:
	# rdi = n
	# rsi = alpha (double in xmm0)
	# rdx = beta (double in xmm1)
	# rcx = A (ptr)
	# r8  = B (ptr)
	# r9  = tmp (ptr)
	# [rsp+8] = x (ptr)
	# [rsp+16] = y (ptr)

	push	rbp
	mov	rbp, rsp
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15

	# Load stack arguments
	mov	r12, [rbp+16]	# x ptr
	mov	r13, [rbp+24]	# y ptr

	# Save pointer args
	mov	r14, rcx		# A
	mov	r15, r8		# B
	mov	r14, r14		# A already in r14? Let me reassign
	# Let me use different registers:
	# r12 = x
	# r13 = y
	# r14 = A
	# r15 = B
	# rbx = n
	# rcx = tmp

	mov	r14, rcx		# r14 = A (from rcx)
	mov	r15, r8		# r15 = B (from r8)
	mov	rcx, r9		# rcx = tmp (from r9)

	# alpha and beta are in xmm0 and xmm1 (System V)
	# We need to save them since we'll clobber xmm registers
	movsd	xmm2, xmm0	# xmm2 = alpha
	movsd	xmm3, xmm1	# xmm3 = beta

	# Save n
	mov	rbx, rdi		# rbx = n

	# Now:
	# rbx = n
	# r12 = x
	# r13 = y
	# r14 = A
	# r15 = B
	# rcx = tmp
	# xmm2 = alpha
	# xmm3 = beta

	# Loop 1: Compute tmp = A * x
	# For each i from 0 to n-1:
	#   tmp[i] = sum_{j=0}^{n-1} A[i*n + j] * x[j]

	mov	r12, r12		# r12 still = x
	mov	rax, 0		# i = 0
	.loop1:
	cmp	rax, rbx
	jge	.loop1_done

	# Compute row i of A dotted with x
	pxor	xmm0, xmm0		# accumulator = 0

	# A row i base = A + i*n
	mov	r11, rax
	mov	r11, r11
	imul	r11, rbx		# r11 = i * n
	shl	r11, 3			# r11 = i * n * 8 (byte offset)
	lea	r11, [r14 + r11]	# r11 = &A[i][0]

	mov	rdi, 0		# j = 0
	.inner1:
	cmp	rdi, rbx
	jge	.inner1_done

	# Load A[i][j] and x[j]
	movsd	xmm1, [r11 + rdi*8]
	movsd	xmm4, [r12 + rdi*8]
	mulsd	xmm1, xmm4
	addsd	xmm0, xmm1

	inc	rdi
	jmp	.inner1
	.inner1_done:

	# Store tmp[i] = accumulator
	movsd	[rcx + rax*8], xmm0

	inc	rax
	jmp	.loop1
	.loop1_done:

	# Loop 2: Compute y[i] = alpha * tmp[i] + beta * (B*x)[i]
	# For each i from 0 to n-1:
	#   bx_i = sum_{j=0}^{n-1} B[i*n + j] * x[j]
	#   y[i] = alpha * tmp[i] + beta * bx_i

	mov	rax, 0		# i = 0
	.loop2:
	cmp	rax, rbx
	jge	.loop2_done

	# Compute row i of B dotted with x
	pxor	xmm0, xmm0		# accumulator for B*x row i

	# B row i base = B + i*n
	mov	r11, rax
	imul	r11, rbx		# r11 = i * n
	shl	r11, 3			# r11 = i * n * 8 (byte offset)
	lea	r11, [r15 + r11]	# r11 = &B[i][0]

	mov	rdi, 0		# j = 0
	.inner2:
	cmp	rdi, rbx
	jge	.inner2_done

	# Load B[i][j] and x[j]
	movsd	xmm1, [r11 + rdi*8]
	movsd	xmm4, [r12 + rdi*8]
	mulsd	xmm1, xmm4
	addsd	xmm0, xmm1

	inc	rdi
	jmp	.inner2
	.inner2_done:

	# Now xmm0 = (B*x)[i]
	# Load tmp[i]
	movsd	xmm4, [rcx + rax*8]

	# y[i] = alpha * tmp[i] + beta * (B*x)[i]
	mulsd	xmm4, xmm2		# xmm4 = alpha * tmp[i]
	mulsd	xmm0, xmm3		# xmm0 = beta * (B*x)[i]
	addsd	xmm4, xmm0		# xmm4 = y[i]

	# Store y[i]
	movsd	[r13 + rax*8], xmm4

	inc	rax
	jmp	.loop2
	.loop2_done:

	# Epilogue
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	pop	rbp
	ret

	.size	gesummv, .-gesummv
	.section	.note.GNU-stack,"",@progbits
