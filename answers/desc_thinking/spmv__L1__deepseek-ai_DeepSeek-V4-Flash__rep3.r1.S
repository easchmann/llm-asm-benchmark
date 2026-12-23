	.text
	.globl	spmv
	.type	spmv, @function

spmv:
	# Args: rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col, r8 = val, r9 = x, 8(%rsp) = y
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	# Load y pointer from stack
	mov	16(%rbp), %r10		# y

	xor	%r11d, %r11d		# i = 0 (row index)

.Lrow_loop:
	cmp	%rdi, %r11
	jge	.Ldone

	# Load rowptr[i] and rowptr[i+1]
	mov	(%rdx,%r11,8), %r12	# r12 = rowptr[i]
	mov	8(%rdx,%r11,8), %r13	# r13 = rowptr[i+1]

	cmp	%r12, %r13
	jle	.Lempty_row

	# Process row: k = r12 to r13-1
	mov	%r12, %rax		# k = rowptr[i]
	xorpd	%xmm0, %xmm0		# sum = 0.0

.Lrow_inner:
	cmp	%r13, %rax
	jge	.Lstore_row

	# Load col[k] and val[k]
	mov	(%rcx,%rax,8), %rbx	# rbx = col[k]
	movsd	(%r8,%rax,8), %xmm1	# xmm1 = val[k]

	# Multiply by x[col[k]]
	mulsd	(%r9,%rbx,8), %xmm1	# xmm1 = val[k] * x[col[k]]

	# Add to sum
	addsd	%xmm1, %xmm0		# sum += xmm1

	inc	%rax			# k++
	jmp	.Lrow_inner

.Lstore_row:
	movsd	%xmm0, (%r10,%r11,8)	# y[i] = sum
	jmp	.Lnext_row

.Lempty_row:
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, (%r10,%r11,8)	# y[i] = 0.0
	jmp	.Lnext_row

.Lnext_row:
	inc	%r11			# i++
	jmp	.Lrow_loop

.Ldone:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	spmv, .-spmv
