	.text
	.globl spmv
	.type spmv, @function
spmv:
	# Save callee-saved registers (RBX, RBP, R12-R15)
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	# Copy arguments to callee-saved registers
	mov	%rdi, %r12		# nrows
	mov	%rdx, %r13		# rowptr
	mov	%rcx, %r14		# col
	mov	%r8, %r15		# val
	mov	%r9, %rbx		# x
	mov	56(%rsp), %rbp	# y (on stack)

	# i = 0
	xor	%rdi, %rdi

.Lrow_loop:
	cmp	%r12, %rdi
	jge	.Ldone

	# start = rowptr[i], end = rowptr[i+1]
	mov	(%r13,%rdi,8), %rax	# start
	mov	8(%r13,%rdi,8), %rdx	# end

	# sum = 0.0
	pxor	%xmm0, %xmm0
	mov	%rax, %rcx		# k = start
	cmp	%rdx, %rcx
	jge	.Lstore		# empty row -> store 0

.Linner:
	# col_index = col[k]
	mov	(%r14,%rcx,8), %r8
	# x_val = x[col_index]
	movsd	(%rbx,%r8,8), %xmm1
	# val[k]
	movsd	(%r15,%rcx,8), %xmm2
	# sum += val[k] * x_val
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	inc	%rcx
	cmp	%rdx, %rcx
	jl	.Linner

.Lstore:
	movsd	%xmm0, (%rbp,%rdi,8)	# y[i] = sum
	inc	%rdi
	jmp	.Lrow_loop

.Ldone:
	# Restore callee-saved registers
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size	spmv, .-spmv
