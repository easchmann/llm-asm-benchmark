	.globl spmv
	.text

# void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
# Arguments:
#   rdi = nrows
#   rsi = ncols
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   8(%rsp) = y

spmv:
	# Save callee-saved registers
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$8, %rsp			# align stack to 16 bytes

	# Load y pointer from stack
	movq	16(%rsp), %r10			# r10 = y

	# Initialize row counter
	xorl	%eax, %eax			# eax = row index
	movq	%rdx, %r11			# r11 = current rowptr position
	leaq	(%rdx,%rdi,8), %r13		# r13 = &rowptr[nrows]

.Lrow_loop:
	cmpq	%r13, %r11
	je	.Ldone

	# Get row boundaries
	movq	(%r11), %r12			# r12 = start index for this row
	movq	8(%r11), %r14			# r14 = end index (start of next row)
	addq	$8, %r11

	cmpq	%r12, %r14
	je	.Lempty_row			# if start == end, row is empty

	# Process the row
	xorpd	%xmm0, %xmm0			# sum = 0.0
	movq	%r12, %rbx			# rbx = idx = start

.Lnnz_loop:
	# Get column index and value
	movq	(%rcx,%rbx,8), %r15		# col_idx = col[idx]
	movsd	(%r8,%rbx,8), %xmm1		# val = val[idx]

	# Load x[col_idx]
	movsd	(%r9,%r15,8), %xmm2		# x_val = x[col_idx]
	mulsd	%xmm2, %xmm1			# val * x_val
	addsd	%xmm1, %xmm0			# sum += val * x_val

	incq	%rbx
	cmpq	%r14, %rbx
	jne	.Lnnz_loop

	# Store result to y[row]
	movsd	%xmm0, (%r10,%rax,8)
	jmp	.Lnext_row

.Lempty_row:
	# Store zero for empty row
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, (%r10,%rax,8)

.Lnext_row:
	incq	%rax
	jmp	.Lrow_loop

.Ldone:
	# Restore callee-saved registers
	addq	$8, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.section .note.GNU-stack,"",@progbits
