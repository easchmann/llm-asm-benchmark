	.text
	.globl spmv
	.type spmv, @function

# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
# rdi = nrows
# rsi = ncols
# rdx = rowptr
# rcx = col
# r8  = val
# r9  = x
# (stack) -> y

spmv:
	# Save callee-saved registers
	push %rbx
	push %rbp
	push %r12
	push %r13
	push %r14
	push %r15

	# Load stack argument y into r10 (at offset 48 after 6 pushes)
	movq 48(%rsp), %r10

	# r11 = row index i = 0
	xor %r11d, %r11d

	# Loop over rows
.Lrow_loop:
	cmp %rdi, %r11
	jge .Ldone

	# r12 = rowptr[i]
	movq (%rdx, %r11, 8), %r12
	# r13 = rowptr[i+1]
	movq 8(%rdx, %r11, 8), %r13
	# Accumulator for row dot product
	xorpd %xmm0, %xmm0   # acc = 0.0

	# Check if row is empty
	cmp %r12, %r13
	je .Lstore_row

	# r14 = k = rowptr[i]
	mov %r12, %r14

	# Try to process 2 elements at a time using SSE (safer with longs)
	mov %r13, %rax
	sub %r12, %rax   # rax = number of nonzeros in this row
	mov %rax, %rbx
	and $1, %rbx     # remainder after 2-blocks
	sub %rbx, %rax   # number of elements in full 2-blocks
	je .Lscalar_loop

	# r15 = end of vectorizable section
	leaq (%r12, %rax), %r15

	# Process 2 elements at a time
.Lvector_loop:
	cmp %r15, %r14
	jge .Lscalar_loop

	# Load 2 column indices
	movq (%rcx, %r14, 8), %rax
	movq 8(%rcx, %r14, 8), %rbx
	# Load 2 values from val
	movsd (%r8, %r14, 8), %xmm1
	movsd 8(%r8, %r14, 8), %xmm2
	# Load x[col[k]] and x[col[k+1]]
	movsd (%r9, %rax, 8), %xmm3
	movsd (%r9, %rbx, 8), %xmm4
	# Multiply and add
	mulsd %xmm3, %xmm1
	mulsd %xmm4, %xmm2
	addsd %xmm2, %xmm1
	addsd %xmm1, %xmm0

	# Advance k by 2
	add $2, %r14
	jmp .Lvector_loop

.Lscalar_loop:
	# Process any remaining elements one at a time
	cmp %r13, %r14
	jge .Lfinish_row

	# Scalar iteration
	movq (%rcx, %r14, 8), %rax
	movsd (%r8, %r14, 8), %xmm1
	mulsd (%r9, %rax, 8), %xmm1
	addsd %xmm1, %xmm0

	inc %r14
	jmp .Lscalar_loop

.Lfinish_row:
	# Acc is already in xmm0 (scalar)

.Lstore_row:
	# y[i] = acc (in xmm0)
	movsd %xmm0, (%r10, %r11, 8)

	# Next row
	inc %r11
	jmp .Lrow_loop

.Ldone:
	# Restore callee-saved registers
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbp
	pop %rbx
	ret
	.size spmv, .-spmv
