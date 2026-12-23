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
	# 7th arg (y) is on the stack at 8(%rsp) on entry

	# We will use:
	# rdi  = nrows (counter, decremented)
	# rsi  = end position of current row (rowptr[i+1])
	# rdx  = pointer to rowptr[i], advances by 8 each row
	# rcx  = col pointer (constant)
	# r8   = val pointer (constant)
	# r9   = x pointer (constant)
	# r10  = y pointer, advances by 8 each row
	# rax  = k (current nonzero index)
	# r11  = temporary for col[k]
	# xmm0 = row sum
	# xmm1 = temporary

	# Load y pointer from stack (7th argument)
	# On entry, the stack layout is:
	# 0(%rsp) = return address
	# 8(%rsp) = 7th argument (y)
	movq	8(%rsp), %r10		# r10 = y pointer

	# rdi = nrows (already there, will use as counter)
	# rdx = rowptr pointer (already there)
	
.Lrow_loop:
	testq	%rdi, %rdi
	jle	.Ldone

	# Load rowptr[i] and rowptr[i+1]
	movq	(%rdx), %rax		# rax = rowptr[i] = start
	movq	8(%rdx), %rsi		# rsi = rowptr[i+1] = end

	# Initialize sum to 0.0
	pxor	%xmm0, %xmm0

	# Check if row is empty
	cmpq	%rsi, %rax
	je	.Lstore_y

.Linner:
	cmpq	%rsi, %rax
	jge	.Lstore_y

	# Load col[k]
	movq	(%rcx, %rax, 8), %r11	# r11 = col[k]

	# Load val[k]
	movsd	(%r8, %rax, 8), %xmm1	# xmm1 = val[k]

	# Load x[col[k]]
	movsd	(%r9, %r11, 8), %xmm2	# xmm2 = x[col[k]]

	# Compute val[k] * x[col[k]]
	mulsd	%xmm2, %xmm1

	# Add to sum
	addsd	%xmm1, %xmm0

	# Increment k
	incl	%rax
	jmp	.Linner

.Lstore_y:
	# Store y[i] = sum
	movsd	%xmm0, (%r10)

	# Advance to next row
	addq	$8, %rdx			# rowptr pointer += 8
	addq	$8, %r10			# y pointer += 8
	decq	%rdi				# nrows--

	jmp	.Lrow_loop

.Ldone:
	ret

	.size	spmv, .-spmv
	.ident	"GCC: (GNU) 12.0.0"
