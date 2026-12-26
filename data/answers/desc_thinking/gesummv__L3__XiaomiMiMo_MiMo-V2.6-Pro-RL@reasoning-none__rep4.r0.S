	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	push	rbp
	mov	rbp, rsp
	# Align stack to 32 bytes (rbp is stable)
	push	rdi
	push	rsi

	# Save arguments for later
	push	rdi			# n
	push	rsi			# A
	push	rdx			# B
	push	rcx			# tmp
	push	r8			# x
	push	r9			# y

	mov	rax, rdi		# rax = n
	mov	rdi, rsi		# rdi = A
	mov	rsi, rdx		# rsi = B
	mov	rdx, rcx		# rdx = tmp
	mov	rcx, r8			# rcx = x
	mov	r8, r9			# r8 = y

	movsd	QWORD PTR [rbp-56], xmm0	# alpha
	movsd	QWORD PTR [rbp-64], xmm1	# beta

	# i = 0
	xor	r10, r10

.tmp_loop:
	cmp	r10, rax
	jge	.tmp_loop_end

	# Compute A[i,:] * x
	mov	rdi, rsi		# row ptr in A: A + i*n
	imul	rdi, rax
	lea	rdi, [rsi + rdi*8]
	mov	rsi, rcx		# x
	mov	r9, rax			# counter
	xorpd	xmm0, xmm0
	xorpd	xmm1, xmm1
	mov	r11, r9
	and	r11, 3
	xorpd	xmm2, xmm2
	xorpd	xmm3, xmm3
	jmp	.tmp_inner_start

.tmp_inner_loop:
	cmp	r11, 0
	jne	.tmp_inner_start
	add	rdi, 32
	add	rsi, 32
	sub	r9, 4
	mov	r11, r9
	and	r11, 3
.tmp_inner_start:
	cmp	r9, 0
	je	.tmp_inner_end
	movsd	xmm2, QWORD PTR [rdi]
	mulsd	xmm2, QWORD PTR [rsi]
	addsd	xmm0, xmm2
	add	rdi, 8
	add	rsi, 8
	dec	r9
	mov	r11, r9
	and	r11, 3
	jmp	.tmp_inner_loop

.tmp_inner_end:
	movsd	QWORD PTR [rdx], xmm0

	# Compute B[i,:] * x
	mov	rdi, rsi		# row ptr in B: B + i*n
	imul	rdi, rax
	lea	rdi, [rsi + rdi*8]
	mov	rsi, rcx		# x
	mov	r9, rax			# counter
	xorpd	xmm0, xmm0
	xorpd	xmm1, xmm1
	mov	r11, r9
	and	r11, 3
	xorpd	xmm2, xmm2
	xorpd	xmm3, xmm3
	jmp	.tmp_inner2_start

.tmp_inner2_loop:
	cmp	r11, 0
	jne	.tmp_inner2_start
	add	rdi, 32
	add	rsi, 32
	sub	r9, 4
	mov	r11, r9
	and	r11, 3
.tmp_inner2_start:
	cmp	r9, 0
	je	.tmp_inner2_end
	movsd	xmm2, QWORD PTR [rdi]
	mulsd	xmm2, QWORD PTR [rsi]
	addsd	xmm0, xmm2
	add	rdi, 8
	add	rsi, 8
	dec	r9
	mov	r11, r9
	and	r11, 3
	jmp	.tmp_inner2_loop

.tmp_inner2_end:
	movsd	QWORD PTR [rdx + r10*8], xmm0

	inc	r10
	jmp	.tmp_loop

.tmp_loop_end:

	# Now compute y[i] = alpha*tmp[i] + beta*B[i,:]*x
	pop	r9			# y
	pop	r8			# x
	pop	rcx			# tmp
	pop	rdx			# B
	pop	rsi			# A
	pop	rdi			# n

	# i = 0
	xor	r10, r10

.y_loop:
	cmp	r10, rdi
	jge	.y_loop_end

	# Compute B[i,:] * x again
	mov	rax, rdx		# row ptr in B: B + i*n
	imul	rax, rdi
	lea	rax, [rdx + rax*8]
	mov	r11, rcx		# x
	mov	r9, rdi			# counter
	xorpd	xmm0, xmm0
	xorpd	xmm1, xmm1
	xorpd	xmm2, xmm2
	xorpd	xmm3, xmm3
	jmp	.y_inner_start

.y_inner_loop:
	movsd	xmm2, QWORD PTR [rax]
	mulsd	xmm2, QWORD PTR [r11]
	addsd	xmm0, xmm2
	add	rax, 8
	add	r11, 8
	dec	r9
.y_inner_start:
	cmp	r9, 0
	jg	.y_inner_loop

	# y[i] = alpha*tmp[i] + beta*xmm0
	movsd	xmm1, QWORD PTR [rbp-56]	# alpha
	mulsd	xmm1, QWORD PTR [rcx + r10*8]
	movsd	xmm2, QWORD PTR [rbp-64]	# beta
	mulsd	xmm2, xmm0
	addsd	xmm1, xmm2
	movsd	QWORD PTR [r8 + r10*8], xmm1

	inc	r10
	jmp	.y_loop

.y_loop_end:
	leave
	ret
	.size	gesummv, .-gesummv
