	.text
	.globl spmv
	.type spmv, @function

spmv:
	# Arguments (System V AMD64):
	# %rdi = nrows
	# %rsi = ncols
	# %rdx = rowptr
	# %rcx = col
	# %r8  = val
	# %r9  = x
	# 8(%rsp) = y

	# Save callee-saved registers
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	push %rbp

	# Load y from stack (now at 40(%rsp) after 6 pushes)
	mov 40(%rsp), %rbx

	# %rdi = nrows
	# %rdx = rowptr
	# %rcx = col
	# %r8  = val
	# %r9  = x
	# %rbx = y

	# Initialize outer loop counter
	movq $0, %r12  # i

	# Check if nrows is 0
	cmpq $0, %rdi
	jle .Ldone

.Louter_loop:
	# Load row_start = rowptr[i] and row_end = rowptr[i+1]
	lea (%rdx,%r12,8), %r13
	movq (%r13), %r14           # row_start = rowptr[i]
	movq 8(%r13), %r15          # row_end = rowptr[i+1]

	# Initialize scalar accumulator to 0
	vxorpd %xmm0, %xmm0, %xmm0

	# Check if row is empty
	cmpq %r15, %r14
	je .Lstore_zero

	# %r14 = current index k (start)
	# %r15 = end index (row_end)

.Linner_loop:
	# Check if we have at least 4 elements left
	subq %r14, %r15  # temp: remaining = row_end - k
	cmpq $4, %r15
	jb .Linner_tail

	# Process 4 elements
	# Element 0
	movq (%rcx,%r14,8), %rax    # j0 = col[k]
	movsd (%r8,%r14,8), %xmm1   # v0 = val[k]
	movsd (%r9,%rax,8), %xmm2   # x[j0]
	vmulsd %xmm2, %xmm1, %xmm1  # v0 * x[j0]
	vaddsd %xmm1, %xmm0, %xmm0

	# Element 1
	addq $1, %r14
	movq (%rcx,%r14,8), %rax
	movsd (%r8,%r14,8), %xmm1
	movsd (%r9,%rax,8), %xmm2
	vmulsd %xmm2, %xmm1, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0

	# Element 2
	addq $1, %r14
	movq (%rcx,%r14,8), %rax
	movsd (%r8,%r14,8), %xmm1
	movsd (%r9,%rax,8), %xmm2
	vmulsd %xmm2, %xmm1, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0

	# Element 3
	addq $1, %r14
	movq (%rcx,%r14,8), %rax
	movsd (%r8,%r14,8), %xmm1
	movsd (%r9,%rax,8), %xmm2
	vmulsd %xmm2, %xmm1, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0

	# Check if done
	cmpq %r15, %r14
	jl .Linner_loop

	# Fall through to tail
	jmp .Lstore_result

.Linner_tail:
	# Handle remaining elements (0-3)
	cmpq %r15, %r14
	je .Lstore_result

.Linner_tail_loop:
	# Process one element
	movq (%rcx,%r14,8), %rax
	movsd (%r8,%r14,8), %xmm1
	movsd (%r9,%rax,8), %xmm2
	vmulsd %xmm2, %xmm1, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0

	addq $1, %r14
	cmpq %r15, %r14
	jl .Linner_tail_loop

.Lstore_result:
	# Store result to y[i]
	movsd %xmm0, (%rbx,%r12,8)

.Lnext_row:
	addq $1, %r12
	cmpq %rdi, %r12
	jl .Louter_loop

.Lstore_zero:
	# Empty row: store 0.0
	movsd %xmm0, (%rbx,%r12,8)

.Lnext_row_zero:
	addq $1, %r12
	cmpq %rdi, %r12
	jl .Louter_loop

.Ldone:
	# Epilogue
	pop %rbp
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	ret

	.size spmv, .-spmv
