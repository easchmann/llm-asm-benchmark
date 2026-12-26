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
	jle .done

.outer_loop:
	# Load row_start = rowptr[i] and row_end = rowptr[i+1]
	lea (%rdx,%r12,8), %r13
	movq (%r13), %r14           # row_start = rowptr[i]
	movq 8(%r13), %r15          # row_end = rowptr[i+1]

	# Initialize scalar accumulator to 0
	vxorpd %xmm0, %xmm0, %xmm0

	# Check if row is empty
	cmpq %r15, %r14
	je .store_zero

	# Inner loop: process nonzeros from row_start to row_end-1
	# %r14 = current index k
	# %r15 = end index

	# Count remaining nonzeros
	subq %r14, %r15  # r15 = number of remaining nonzeros

.inner_vec_loop:
	# Process 4 at a time while remaining >= 4
	cmpq $4, %r15
	jb .inner_tail

	# Load 4 column indices from col[k..k+3]
	lea (%rcx,%r14,8), %rax
	vmovdqu (%rax), %ymm1  # Load 32 bytes = 4 64-bit indices

	# Gather x values
	vpgatherqpd %ymm1, (%r9), %ymm2

	# Load 4 val values from val[k..k+3]
	lea (%r8,%r14,8), %rax
	vmovdqu (%rax), %ymm3  # Load 32 bytes = 4 doubles

	# Multiply: ymm4 = val * x_gathered
	vmulpd %ymm2, %ymm3, %ymm4

	# Reduce 4 doubles in ymm4 to scalar
	vextractf128 $1, %ymm4, %xmm5  # High 128: [a2, a3]
	vaddpd %xmm5, %xmm4, %xmm4     # [a0+a2, a1+a3]
	vhaddpd %xmm4, %xmm4, %xmm4    # [sum, sum]
	vaddsd %xmm4, %xmm0, %xmm0     # Accumulate

	# Update
	addq $4, %r14
	subq $4, %r15
	jmp .inner_vec_loop

.inner_tail:
	# Handle remaining 1, 2, or 3 nonzeros
	cmpq $0, %r15
	je .store_result

.inner_tail_loop:
	# Load column index
	movq (%rcx,%r14,8), %rbp  # j = col[k]

	# Load val
	movsd (%r8,%r14,8), %xmm1  # v = val[k]

	# Load x[j]
	movsd (%r9,%rbp,8), %xmm2  # x[j]

	# Multiply and add
	vmulsd %xmm2, %xmm1, %xmm1  # v * x[j]
	vaddsd %xmm1, %xmm0, %xmm0  # accumulate

	# Update
	addq $1, %r14
	subq $1, %r15
	cmpq $0, %r15
	jne .inner_tail_loop

.store_result:
	# Store result to y[i]
	movsd %xmm0, (%rbx,%r12,8)
	jmp .next_row

.store_zero:
	# Empty row: store 0.0
	movsd %xmm0, (%rbx,%r12,8)

.next_row:
	addq $1, %r12
	cmpq %rdi, %r12
	jl .outer_loop

.done:
	# Epilogue
	pop %rbp
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	ret
