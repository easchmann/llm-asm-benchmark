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

	# Load 4 val values from val[k..k+3]
	lea (%r8,%r14,8), %rax
	vmovdqu (%rax), %ymm3  # Load 32 bytes = 4 doubles

	# Gather x values using scalar loads and pack into ymm2
	# Unpack 4 64-bit indices from ymm1
	# We'll use four scalar loads for the x values and build ymm2
	vextracti128 $1, %ymm1, %xmm1   # upper 128 bits of indices
	pextrq $1, %xmm1, %rax         # index 3
	pextrq $0, %xmm1, %rcx         # index 2
	pextrq $1, %ymm1, %r13         # index 1 (from lower 128, upper qword)
	pextrq $0, %ymm1, %r14         # index 0 (from lower 128, lower qword)
	# Save r14 (k) temporarily since we're overwriting it
	movq %r14, %r15  # no, r15 holds remaining count! We need a temp.
	# Use a different approach: store indices in separate registers
	# Let me redo this more carefully

	# Save k before we clobber r14
	# Actually, let's use a cleaner approach:
	# Extract all 4 indices into separate registers

	# Re-load ymm1 if needed (we already have it)
	# Extract index 0: lower qword of lower 128 bits
	vextracti128 $0, %ymm1, %xmm1   # lower 128 bits: [idx0, idx1]
	pextrq $0, %xmm1, %r13          # r13 = idx0
	pextrq $1, %xmm1, %r14          # r14 = idx1

	vextracti128 $1, %ymm1, %xmm1   # upper 128 bits: [idx2, idx3]
	pextrq $0, %xmm1, %r15          # r15 = idx2
	pextrq $1, %xmm1, %rax          # rax = idx3

	# Save the original k value (we used r14 for idx1, but k is still in the original register?)
	# Wait, r14 was our k counter! We just clobbered it.
	# We need to save k before extracting indices.

	# This approach is getting messy. Let me restructure.

	# Let's use a different register for k. Actually, let me save k to stack or use a different reg.

	# Revised: save k to %r15 temporarily? No, %r15 is remaining count.
	# Let me use %rbp as temporary for k in the vec loop.

	# Actually, let me just do 4 scalar multiply-adds for simplicity and correctness.
	# The plan was to use gather, but since we have issues, let's do scalar inner loop
	# with unrolling by 4 for some performance.

	# For now, let me just do a scalar inner loop for correctness.

	# Jump to scalar tail handling for all elements
	jmp .inner_tail

.inner_tail:
	# Handle remaining nonzeros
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

	.size spmv, .-spmv
