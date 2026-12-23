	.text
	.globl spmv
	.type spmv, @function
spmv:
	# Load y pointer from stack (7th argument)
	mov 8(%rsp), %r10

	# Save callee-saved registers
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15

	mov %rdi, %rbx          # rbx = nrows
	xor %r11d, %r11d        # r11 = i (row index)

.Louter:
	cmp %rbx, %r11
	jge .Ldone

	# Load start and end of row i
	mov (%rdx, %r11, 8), %r12   # start = rowptr[i]
	mov 8(%rdx, %r11, 8), %r13  # end   = rowptr[i+1]

	# s = 0.0
	xorpd %xmm0, %xmm0

	mov %r12, %r14          # k = start
	cmp %r13, %r14
	jge .Lstore

.Linner:
	# col_index = col[k]
	mov (%rcx, %r14, 8), %r15
	# tmp = val[k] * x[col_index]
	movsd (%r8, %r14, 8), %xmm1
	mulsd (%r9, %r15, 8), %xmm1
	# s += tmp
	addsd %xmm1, %xmm0

	inc %r14
	cmp %r13, %r14
	jl .Linner

.Lstore:
	movsd %xmm0, (%r10, %r11, 8)   # y[i] = s

	inc %r11
	jmp .Louter

.Ldone:
	# Restore callee-saved registers
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	ret
	.size spmv, .-spmv
