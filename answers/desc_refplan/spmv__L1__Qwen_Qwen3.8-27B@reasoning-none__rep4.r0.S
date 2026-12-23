	.file	"spmv.S"
	.text
	.globl	spmv
	.type	spmv, @function
spmv:
	pushq	%rbp
	movq	%rsp, %rbp
	# Load y pointer (7th arg)
	movq	8(%rbp), %r10

	# rdi = nrows
	# rsi = ncols (unused)
	# rdx = rowptr
	# rcx = col
	# r8 = val
	# r9 = x

	# rdi: row counter (will hold current row index)
	movq	%rdi, %r12		# r12 = nrows
	movq	$0, %rdi		# rdi = current row i

.Lrow_loop:
	cmpq	%r12, %rdi
	je	.Ldone

	# k_start = rowptr[i]
	movq	(%rdx, %rdi, 8), %rax		# rax = rowptr[i]
	# k_end = rowptr[i+1]
	movq	8(%rdx, %rdi, 8), %rsi	# rsi = rowptr[i+1]

	# Initialize sum
	pxor	%xmm0, %xmm0

	# Inner loop: for k = k_start to k_end-1
	cmpq	%rax, %rsi
	je	.Lstore_y		# empty row

	movq	%rax, %r11		# r11 = k

.Linner:
	cmpq	%rsi, %r11
	je	.Lstore_y

	# col_idx = col[k]
	salq	$3, %r11		# offset = k * 8
	movq	(%rcx, %r11), %r11	# r11 = col[k]

	# val_k = val[k]
	# But we need k, not offset. Let me redo this.
	# Actually, let me keep k in a separate register.
	# Let me restart with cleaner register usage.

	# Let me use:
	# r11 = k (current nonzero index)
	# Load col[k]
	movq	(%rcx, %r11, 8), %r13		# r13 = col[k]
	# Load val[k]
	movsd	(%r8, %r11, 8), %xmm1		# xmm1 = val[k]
	# Load x[col[k]]
	salq	$3, %r13				# offset = col[k] * 8
	movsd	(%r9, %r13), %xmm2		# xmm2 = x[col[k]]
	# sum += val[k] * x[col[k]]
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	# k++
	addq	$1, %r11
	jmp	.Linner

.Lstore_y:
	# Store sum to y[i]
	movq	%rdi, %r13
	salq	$3, %r13
	movsd	%xmm0, (%r10, %r13)

	# Next row
	addq	$1, %rdi
	jmp	.Lrow_loop

.Ldone:
	popq	%rbp
	ret
	.size	spmv, .-spmv
	.ident	"GCC: (GNU) 12.0.0"
