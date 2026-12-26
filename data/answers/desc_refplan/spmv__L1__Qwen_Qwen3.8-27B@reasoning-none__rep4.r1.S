	.file	"spmv.S"
	.text
	.globl	spmv
	.type	spmv, @function
spmv:
	# Arguments:
	# rdi = nrows
	# rsi = ncols
	# rdx = rowptr
	# rcx = col
	# r8  = val
	# r9  = x
	# [rsp] = y

	# Load y pointer from stack
	movq	(%rsp), %r10

	# We'll iterate over rows.
	# rdi = current row index i (0-based), will go from 0 to nrows-1
	# We need to save nrows
	movq	%rdi, %r12		# r12 = nrows

	movq	$0, %rdi		# i = 0

.Lrow_loop:
	cmpq	%r12, %rdi
	je	.Ldone

	# k_start = rowptr[i]
	# k_end = rowptr[i+1]
	movq	(%rdx, %rdi, 8), %rax		# rax = rowptr[i]
	movq	8(%rdx, %rdi, 8), %r13	# r13 = rowptr[i+1]

	# Initialize sum to 0.0
	pxor	%xmm0, %xmm0

	# If k_start >= k_end, skip to store
	cmpq	%rax, %r13
	jae	.Lstore_y

	# Inner loop: k from k_start to k_end-1
	# rax = k
	movq	%rax, %r14		# r14 = k

.Linner:
	cmpq	%r13, %r14
	jae	.Lstore_y

	# col_idx = col[k]
	movq	(%rcx, %r14, 8), %r15	# r15 = col[k]

	# val_k = val[k]
	movsd	(%r8, %r14, 8), %xmm1	# xmm1 = val[k]

	# x_val = x[col[k]]
	movsd	(%r9, %r15, 8), %xmm2	# xmm2 = x[col[k]]

	# sum += val[k] * x[col[k]]
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	# k++
	addq	$1, %r14
	jmp	.Linner

.Lstore_y:
	# Store sum to y[i]
	movsd	%xmm0, (%r10, %rdi, 8)

	# Next row
	addq	$1, %rdi
	jmp	.Lrow_loop

.Ldone:
	ret
	.size	spmv, .-spmv
	.ident	"GCC: (GNU) 12.0.0"
