	.text
	.globl	spmv
	.type	spmv, @function

spmv:
	# System V: rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col, r8=val, r9=x, stack+8=y
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$8, %rsp			# align stack

	mov	%rdi, %r12			# nrows
	mov	%rsi, %r13			# ncols
	mov	%rdx, %r14			# rowptr
	mov	%rcx, %r15			# col
	mov	%r8, %rbx			# val
	mov	%r9, %rcx			# x
	mov	16(%rbp), %rax			# y

	movq	$0, %r10			# i = 0

.Lrow_loop:
	cmp	%r12, %r10
	jge	.Ldone

	# Load row start and end
	mov	(%r14,%r10,8), %rsi		# rowptr[i]
	mov	1(%r14,%r10,8), %rdi		# rowptr[i+1]  (scaled by 8 done implicitly)

	# Set s = 0.0
	xorpd	%xmm0, %xmm0

	cmp	%rsi, %rdi
	je	.Lstore_result

	# Number of elements = k from rowptr[i] to rowptr[i+1]-1
	mov	%rdi, %r11
	sub	%rsi, %r11			# count = rowptr[i+1] - rowptr[i]

	# We'll manually loop; simple scalar version for clarity
	# (One could vectorize, but this is safe and handles all sizes)
	mov	%rsi, %rdx			# k = rowptr[i]
.Lelem_loop:
	cmp	%rdi, %rdx
	jge	.Lstore_result

	# val[k] * x[col[k]]
	mov	(%r15,%rdx,8), %rax		# col[k]
	movsd	(%rcx,%rax,8), %xmm1		# x[col[k]]
	mulsd	(%rbx,%rdx,8), %xmm1		# val[k] * x[col[k]]
	addsd	%xmm1, %xmm0			# s += ...

	inc	%rdx
	jmp	.Lelem_loop

.Lstore_result:
	movsd	%xmm0, (%rax,%r10,8)		# y[i] = s

	inc	%r10
	jmp	.Lrow_loop

.Ldone:
	sub	$-8, %rsp			# restore stack
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.size	spmv, .-spmv
