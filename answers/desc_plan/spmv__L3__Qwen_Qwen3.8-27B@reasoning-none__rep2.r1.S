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

	# %rdi = nrows, save it for the loop bound
	movq %rdi, %rbx           # %rbx = nrows

	# Outer loop: i from 0 to nrows-1
	# %rdi will be used as the row index i
	movq $0, %rdi

.spmv_outer_loop:
	cmpq %rbx, %rdi
	jge .spmv_done

	# Load rowptr[i] and rowptr[i+1]
	# rowptr is in %rdx
	movq (%rdx, %rdi, 8), %r10    # r10 = rowptr[i] = start
	movq 8(%rdx, %rdi, 8), %r11   # r11 = rowptr[i+1] = end

	# Initialize accumulator to 0.0
	# Use xorps to set xmm0 to 0.0
	xorps %xmm0, %xmm0

	# Setup pointers to col[start] and val[start]
	# col is in %rcx, val is in %r8
	movq %r10, %r12
	salq $3, %r12                 # r12 = start * 8
	leaq (%rcx, %r12), %r13      # r13 = &col[start]
	leaq (%r8, %r12), %r14       # r14 = &val[start]

.spmv_inner_loop:
	cmpq %r11, %r10
	jge .spmv_inner_done

	# Load column index k = col[j]
	movq (%r13), %r15             # r15 = col[j]

	# Load value val[j]
	movsd (%r14), %xmm1           # xmm1 = val[j]

	# Compute address x[k] = x + k*8
	salq $3, %r15                 # r15 = k * 8
	movsd (%r9, %r15), %xmm2      # xmm2 = x[k]

	# Multiply: xmm1 = val[j] * x[k]
	mulsd %xmm2, %xmm1

	# Accumulate: xmm0 += val[j] * x[k]
	addsd %xmm1, %xmm0

	# Update pointers and counter
	addq $8, %r13                 # next col
	addq $8, %r14                 # next val
	incq %r10                     # j++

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
