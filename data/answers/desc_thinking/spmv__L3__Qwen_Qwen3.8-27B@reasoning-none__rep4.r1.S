	.text
	.globl spmv
	.type spmv, @function
spmv:
	# void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
	# rdi = nrows
	# rsi = ncols
	# rdx = rowptr
	# rcx = col
	# r8  = val
	# r9  = x
	# [rsp+0] = y (7th arg)

	# Save callee-saved registers we'll use
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Load y from stack
	# After 5 pushes, the 7th argument (y) is at [rsp+40]
	movq 40(%rsp), %rbx      # rbx = y

	# Register assignments:
	# rdi = nrows
	# rsi = ncols
	# rdx = rowptr
	# rcx = col
	# r8  = val
	# r9  = x
	# rbx = y
	# r12 = nrows (copy for loop)
	# r13 = i (row index)
	# r14 = start (rowptr[i])
	# r15 = end (rowptr[i+1])
	# r10 = j (column index in inner loop)
	# r11 = col_idx (temporary)

	movq %rdi, %r12          # r12 = nrows

	# Outer loop: i from 0 to nrows-1
	movq $0, %r13             # i = 0

.Lrow_loop:
	cmpq %r12, %r13
	jge .Ldone

	# load rowptr[i] and rowptr[i+1]
	movq (%rdx,%r13,8), %r14   # r14 = rowptr[i] = start
	movq 8(%rdx,%r13,8), %r15  # r15 = rowptr[i+1] = end

	# Initialize accumulator to 0.0
	pxor %xmm0, %xmm0

	# Inner loop: j from start to end-1
	movq %r14, %r10           # r10 = j = start

.Linner_loop:
	cmpq %r15, %r10
	jge .Linner_done

	# col_idx = col[j]
	movq (%rcx,%r10,8), %r11  # r11 = col[j]

	# val_j = val[j]
	movsd (%r8,%r10,8), %xmm1  # xmm1 = val[j]

	# x_val = x[col_idx]
	movsd (%r9,%r11,8), %xmm2  # xmm2 = x[col_idx]

	# xmm0 += xmm1 * xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0

	# j++
	incq %r10
	jmp .Linner_loop

.Linner_done:
	# Store y[i] = xmm0
	movsd %xmm0, (%rbx,%r13,8)

	# i++
	incq %r13
	jmp .Lrow_loop

.Ldone:
	# Epilogue
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size spmv, .-spmv
