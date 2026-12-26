	.file	"spmv.S"
	.text
	.globl	spmv
	.type	spmv, @function
spmv:
	# System V calling convention for 7 arguments:
	# rdi = nrows
	# rsi = ncols
	# rdx = rowptr
	# rcx = col
	# r8  = val
	# r9  = x
	# 7th arg (y) is on the stack at 8(%rsp)

	# Save callee-saved registers we will use
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Load y pointer from stack (7th argument)
	movq	8(%rsp), %r12		# r12 = y pointer

	# r13 = nrows (we need to keep it since rdi will be used as counter)
	movq	%rdi, %r13		# r13 = nrows

	# Pointers for rowptr and y start
	movq	%rdx, %rbx			# rbx = current rowptr pointer
	movq	%r12, %r14			# r14 = current y pointer

	# i = 0, count of rows remaining
	movq	$0, %r15			# r15 = i

.Lrow_loop:
	cmpq	%r13, %r15
	jge	.Ldone

	# k_start = rowptr[i]
	# k_end = rowptr[i+1]
	movq	(%rbx), %rax		# rax = rowptr[i]
	movq	8(%rbx), %rsi		# rsi = rowptr[i+1]

	# Initialize sum to 0.0
	pxor	%xmm0, %xmm0

	# If k_start >= k_end, skip to store
	cmpq	%rax, %rsi
	jge	.Lstore_y

	# Inner loop: k from k_start to k_end-1
	# rax = k (current index)

.Linner:
	cmpq	%rsi, %rax
	jge	.Lstore_y

	# col_idx = col[k]
	movq	(%rcx, %rax, 8), %rbx	# rbx = col[k]

	# val_k = val[k]
	movsd	(%r8, %rax, 8), %xmm1	# xmm1 = val[k]

	# x_val = x[col[k]]
	movsd	(%r9, %rbx, 8), %xmm2	# xmm2 = x[col[k]]

	# sum += val[k] * x[col[k]]
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	# k++
	addq	$1, %rax
	jmp	.Linner

.Lstore_y:
	# Store sum to y[i]
	movsd	%xmm0, (%r14)

	# Next row: advance pointers and counter
	addq	$8, %rbx			# rowptr pointer += 8
	addq	$8, %r14			# y pointer += 8
	addq	$1, %r15			# i++

	jmp	.Lrow_loop

.Ldone:
	# Restore callee-saved registers
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx

	ret

	.size	spmv, .-spmv
	.ident	"GCC: (GNU) 12.0.0"
