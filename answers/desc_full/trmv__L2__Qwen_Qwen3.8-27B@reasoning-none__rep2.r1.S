	.file	"trmv.s"
	.text
	.globl	trmv
	.type	trmv, @function
trmv:
	push	rbp
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15
	mov	rbp, rsp
	sub	rsp, 32

	# rdi = n, rsi = L, rdx = x, rcx = y
	mov	r12, rdi		# r12 = n
	mov	r13, rsi		# r13 = L
	mov	r14, rdx		# r14 = x
	mov	r15, rcx		# r15 = y

	# i will go from 0 to n-1
	mov	rax, 0		# rax = i

.L_outer_loop:
	cmp	rax, r12
	je	.L_end_loop

	# For current i (in rax), compute y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]
	# Accumulator in xmm0
	pxor	xmm0, xmm0

	# j from 0 to i
	mov	rbx, 0		# rbx = j
	test	rax, rax
	jle	.L_store_y

	# Compute base of row i: L + (i*n)*8
	# Use imul
	mov	r11, rax		# r11 = i
	mov	r10, r12		# r10 = n
	imul	r11, r10		# r11 = i * n
	shl	r11, 3		# r11 = i * n * 8
	add	r11, r13		# r11 = &L[i][0]

	# r11 = pointer to L[i][0]
	# r14 = pointer to x[0]
	mov	r10, r14		# r10 = &x[0]
	mov	rcx, rax		# rcx = i (number of terms to sum)

.L_inner_loop:
	movsd	xmm1, [r11]	# xmm1 = L[i][j]
	movsd	xmm2, [r10]	# xmm2 = x[j]
	mulsd	xmm1, xmm2	# xmm1 = product
	addsd	xmm0, xmm1	# xmm0 += product
	add	r11, 8		# r11 += 8
	add	r10, 8		# r10 += 8
	dec	rcx
	jne	.L_inner_loop

.L_store_y:
	# Store y[i] = xmm0
	# y[i] is at r15 + i*8
	mov	r10, rax		# r10 = i
	shl	r10, 3		# r10 = i*8
	add	r10, r15		# r10 = &y[i]
	movsd	[r10], xmm0

	# Next i
	inc	rax
	jmp	.L_outer_loop

.L_end_loop:
	mov	rsp, rbp
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	pop	rbp
	ret

	.size	trmv, .-trmv
