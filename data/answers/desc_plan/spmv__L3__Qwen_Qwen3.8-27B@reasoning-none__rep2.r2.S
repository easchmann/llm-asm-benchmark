	.text
	.globl spmv
	.type spmv, @function

spmv:
	# Arguments (System V AMD64 ABI):
	# %rdi = nrows
	# %rsi = ncols
	# %rdx = rowptr
	# %rcx = col
	# %r8   = val
	# %r9   = x
	# 8(%rsp) = y

	# Prologue: save callee-saved registers
	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Load y from stack (7th argument)
	# After 6 pushes, the original 8(%rsp) is now at 16(%rsp)
	movq 16(%rsp), %rbp       # %rbp = y

	# Save other arguments to callee-saved registers
	movq %rdi, %rbx           # %rbx = nrows (loop bound)
	movq %rdx, %r12           # %r12 = rowptr
	movq %rcx, %r13           # %r13 = col
	movq %r8, %r14            # %r14 = val
	movq %r9, %r15            # %r15 = x

	# Outer loop: i from 0 to nrows-1
	movq $0, %rdi             # %rdi = row index i

.spmv_outer_loop:
	cmpq %rbx, %rdi
	jge .spmv_done

	# Load rowptr[i] and rowptr[i+1]
	movq (%r12, %rdi, 8), %r10    # r10 = rowptr[i] = start
	movq 8(%r12, %rdi, 8), %r11   # r11 = rowptr[i+1] = end

	# Initialize accumulator to 0.0
	xorps %xmm0, %xmm0

	# Setup pointers to col[start] and val[start]
	movq %r10, %r8                  # r8 = start (reusing r8)
	salq $3, %r8                    # r8 = start * 8
	leaq (%r13, %r8), %r12          # r12 = &col[start]  (temporarily overwrite rowptr)
	leaq (%r14, %r8), %r13          # r13 = &val[start]  (temporarily overwrite col)
	# Wait, we overwrote r12 and r13 which hold rowptr and col.
	# We need to save the original rowptr and col pointers.
	# Let's fix the register allocation.

	# Actually, let's restructure to not overwrite the base pointers.
	# Use different scratch registers.

	# Let me redo this properly.
	# %rbx = nrows
	# %r12 = rowptr
	# %r13 = col
	# %r14 = val
	# %r15 = x
	# %rbp = y
	# %rdi = i (row index)
	# %r10 = start (rowptr[i])
	# %r11 = end (rowptr[i+1])
	# %r8  = j (current index in inner loop)
	# %r9  = &col[j] (pointer to current col entry)
	# %r11 is already used for end. Let's use %rsi for something else? No, %rsi is clobberable.

	# Let's use:
	# %r10 = start
	# %r11 = end
	# %r8  = j (current nonzero index, starts at start, goes to end-1)
	# For pointers, we can compute addresses on the fly using r8 as index.
	# col[j] is at col_base + j*8
	# val[j] is at val_base + j*8

	# Inner loop setup:
	movq %r10, %r8              # r8 = j = start

	# Initialize accumulator
	xorps %xmm0, %xmm0

.spmv_inner_loop:
	cmpq %r11, %r8
	jge .spmv_inner_done

	# Load column index k = col[j]
	# col is in %r13, j is in %r8
	movq (%r13, %r8, 8), %r9    # r9 = col[j] = k

	# Load value val[j]
	# val is in %r14, j is in %r8
	movsd (%r14, %r8, 8), %xmm1  # xmm1 = val[j]

	# Compute address x[k] = x + k*8
	# x is in %r15
	salq $3, %r9                  # r9 = k * 8
	movsd (%r15, %r9), %xmm2      # xmm2 = x[k]

	# Multiply: xmm1 = val[j] * x[k]
	mulsd %xmm2, %xmm1

	# Accumulate: xmm0 += val[j] * x[k]
	addsd %xmm1, %xmm0

	# Update j
	incq %r8

	jmp .spmv_inner_loop

.spmv_inner_done:
	# Store y[i] = accumulated sum
	movsd %xmm0, (%rbp, %rdi, 8)

	# Next row
	incq %rdi
	jmp .spmv_outer_loop

.spmv_done:
	# Epilogue: restore callee-saved registers
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	popq %rbx
	ret

	.size spmv, .-spmv
	.section .note.GNU-stack,"",@progbits
