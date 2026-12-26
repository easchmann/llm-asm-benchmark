	.text
	.globl	spmv
	.type	spmv, @function

spmv:
	# Save callee-saved registers
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Load y from stack (offset 56 after 6 pushes)
	movq	56(%rsp), %rbx   	# y pointer

	# Move arguments to callee-saved registers
	movq	%rdi, %rbp       	# nrows
	movq	%rdx, %r12       	# rowptr
	movq	%rcx, %r13       	# col
	movq	%r8,  %r14       	# val
	movq	%r9,  %r15       	# x

	# If nrows <= 0, exit
	testq	%rbp, %rbp
	jle	.Lend

	# i = 0 (row counter)
	xorl	%r8d, %r8d

.Lrow_loop:
	# If i >= nrows, exit
	cmpq	%rbp, %r8
	jge	.Lend

	# Load rowptr[i] and rowptr[i+1]
	movq	(%r12,%r8,8), %r9   # row_start
	movq	8(%r12,%r8,8), %rdx # row_end

	# If start >= end, row is empty
	cmpq	%r9, %rdx
	jle	.Lempty_row

	# Non-empty row: compute sum
	xorpd	%xmm0, %xmm0        # sum = 0.0
	movq	%r9, %r10           # k = start

.Lk_loop:
	# If k >= end, store result
	cmpq	%rdx, %r10
	jge	.Lstore_sum

	# Load col[k] and val[k]
	movq	(%r13,%r10,8), %rax # col[k]
	movsd	(%r14,%r10,8), %xmm1 # val[k]
	movsd	(%r15,%rax,8), %xmm2 # x[col[k]]
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	incq	%r10
	jmp	.Lk_loop

.Lstore_sum:
	movsd	%xmm0, (%rbx,%r8,8)  # y[i] = sum
	jmp	.Lnext_row

.Lempty_row:
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, (%rbx,%r8,8)  # y[i] = 0.0

.Lnext_row:
	incq	%r8
	jmp	.Lrow_loop

.Lend:
	# Restore callee-saved registers
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	spmv, .-spmv
