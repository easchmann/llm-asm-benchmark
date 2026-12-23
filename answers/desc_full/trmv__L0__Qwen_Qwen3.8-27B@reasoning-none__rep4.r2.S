	.section .text
	.globl trmv
	.type trmv, @function

trmv:
	# System V AMD64 ABI:
	# %rdi = n
	# %rsi = L (row-major, lower triangle)
	# %rdx = x
	# %rcx = y
	#
	# Compute: y[i] = sum_{j=0..i} L[i*n+j] * x[j]

	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15

	# Save arguments in callee-saved registers
	mov %rdi, %r12   # r12 = n
	mov %rsi, %r13   # r13 = L
	mov %rdx, %r14   # r14 = x
	mov %rcx, %r15   # r15 = y

	# If n == 0, return (though n >= 1 per spec)
	cmp $0, %r12
	je .Ldone

	movq $0, %rax    # rax = i = 0

.Louter:
	cmpq %r12, %rax
	jge .Ldone

	# Compute offset for row i: i * n * 8 bytes
	# L[i*n + j], so row i starts at L + i*n*8
	movq %r12, %rcx
	imulq %rax, %rcx
	# rcx = i * n (number of elements)
	# Convert to bytes: * 8
	shlq $3, %rcx
	leaq (%r13, %rcx), %rbx   # rbx = &L[i*n]

	# Inner loop: j from 0 to i
	movq %rax, %rdx    # rdx = j = 0
	vxorpd %xmm0, %xmm0, %xmm0   # xmm0 = accumulator

.Linner:
	cmpq %rax, %rdx
	jg .Linner_done

	# Load L[i*n + j]
	movsd (%rbx, %rdx, 8), %xmm1
	# Load x[j]
	movsd (%r14, %rdx, 8), %xmm2
	# Multiply
	vmulsd %xmm2, %xmm1, %xmm1
	# Accumulate
	vaddsd %xmm1, %xmm0, %xmm0

	incq %rdx
	jmp .Linner

.Linner_done:
	# Store result to y[i]
	movsd %xmm0, (%r15, %rax, 8)

	incq %rax
	jmp .Louter

.Ldone:
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	ret

	.size trmv, .-trmv
	.section .note.GNU-stack,"",@progbits
