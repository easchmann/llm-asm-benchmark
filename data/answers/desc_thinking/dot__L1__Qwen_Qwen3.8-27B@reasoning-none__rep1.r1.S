	.text
	.globl dot
	.type dot, @function

dot:
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	subq $8, %rsp

	# Save arguments
	movq %rdi, %r14		# r14 = n
	movq %rsi, %r13		# r13 = x pointer
	movq %rdx, %r12		# r12 = y pointer

	# Initialize 4-wide accumulator to 0.0
	pxor %xmm0, %xmm0

	# Compute how many full groups of 4 we can process
	movq %r14, %rax
	shrq $2, %rax
	movq %rax, %rbx		# rbx = number of full groups of 4

	# If there are full groups, process them with SIMD
	cmpq $0, %rbx
	jle .Lsimd_done

.Lsimd_loop:
	# Load 4 doubles from x and y
	movupd (%r13), %xmm1
	movupd (%r12), %xmm2
	# Multiply element-wise
	mulpd %xmm2, %xmm1
	# Add to accumulator (element-wise)
	addpd %xmm1, %xmm0
	# Advance pointers by 32 bytes (4 doubles)
	addq $32, %r13
	addq $32, %r12
	# Decrement counter
	decq %rbx
	jne .Lsimd_loop

.Lsimd_done:
	# Compute remaining elements: n % 4
	movq %r14, %rcx
	andq $3, %rcx
	cmpq $0, %rcx
	jle .Lscalar_done

.Lscalar_loop:
	# Load one double from x and y
	movsd (%r13), %xmm1
	movsd (%r12), %xmm2
	# Multiply
	mulpd %xmm2, %xmm1
	# Add to the low element of accumulator
	addpd %xmm1, %xmm0
	# Advance pointers by 8 bytes
	addq $8, %r13
	addq $8, %r12
	# Decrement counter
	decq %rcx
	jne .Lscalar_loop

.Lscalar_done:
	# Horizontal sum of the 4 elements in xmm0
	# xmm0 = [a, b, c, d]
	# Use haddpd twice to get [a+b+c+d, a+b+c+d, a+b+c+d, a+b+c+d]
	haddpd %xmm0, %xmm0
	haddpd %xmm0, %xmm0
	# Result is in %xmm0 (all elements have the sum)

	# Restore stack and return
	addq $8, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.size dot, .-dot
