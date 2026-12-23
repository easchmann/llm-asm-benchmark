	.text
	.globl spmv
	.type spmv, @function

spmv:
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12

	# Load y from stack: 7th argument is at [rsp+8+32] = [rsp+40]
	# After pushing 4 registers, the 7th argument (which was at [old_rsp+8])
	# is now at [new_rsp + 8 + 32] = [new_rsp + 40].
	movq	40(%rsp), %r10

	# %rdi = nrows
	# %rdx = rowptr
	# %rcx = col
	# %r8  = val
	# %r9  = x
	# %r10 = y

	movq	$0, %rax          # rax = row index i

.spmv_outer:
	cmpq	%rdi, %rax
	jge	.Lspmv_done

	# Load rowptr[i] and rowptr[i+1]
	movq	(%rdx, %rax, 8), %r13   # r13 = rowptr[i]
	movq	8(%rdx, %rax, 8), %r14   # r14 = rowptr[i+1]

	# Initialize accumulator to 0.0
	# Using movq with 0 to zero out the xmm register (lower 64 bits are the double)
	movq	$0, %xmm0

	movq	%r13, %r12      # r12 = j (inner loop counter)

.spmv_inner:
	cmpq	%r14, %r12
	jge	.Lspmv_store_y

	# Load col[j]
	movq	(%rcx, %r12, 8), %r11   # r11 = col[j] (column index)

	# Load x[col[j]]
	movsd	(%r9, %r11, 8), %xmm1  # xmm1 = x[col[j]]

	# Load val[j]
	movsd	(%r8, %r12, 8), %xmm2  # xmm2 = val[j]

	# Multiply
	mulsd	%xmm1, %xmm2           # xmm2 = val[j] * x[col[j]]

	# Accumulate
	addsd	%xmm2, %xmm0           # xmm0 += val[j] * x[col[j]]

	incq	%r12
	jmp	.spmv_inner

.Lspmv_store_y:
	# Store y[i] = accumulator
	movsd	%xmm0, (%r10, %rax, 8)

	incq	%rax
	jmp	.spmv_outer

.Lspmv_done:
	# Epilogue
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	ret

	.size spmv, .-spmv
