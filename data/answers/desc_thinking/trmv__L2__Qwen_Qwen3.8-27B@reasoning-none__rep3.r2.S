	.text
	.globl trmv
	.type trmv, @function

trmv:
	pushq %rbp
	movq %rsp, %rbp
	pushq %r15
	pushq %r14
	pushq %r13
	pushq %r12
	pushq %rbx

	# Arguments:
	# %rdi = n
	# %rsi = L
	# %rdx = x
	# %rcx = y

	movq %rdi, %r12   # n
	movq %rsi, %r13   # L
	movq %rdx, %r14   # x
	movq %rcx, %rbx   # y

	# Check if n == 0
	cmpq $0, %r12
	je .Lend

	movq %r12, %r15   # i counter

.Louter:
	# r15 = i
	# Compute row offset: i * n
	movq %r15, %rax
	imulq %r12
	movq %rax, %r9    # r9 = i*n (row offset in elements)

	movq $0, %r10     # j = 0
	vxorpd %xmm0, %xmm0, %xmm0   # accumulator = 0

.Linner:
	# Load L[i*n + j]
	# Address = L + (i*n + j) * 8 = L + r9*8 + j*8
	movq %r9, %rax
	addq %r10, %rax
	vmovsd (%r13, %rax, 8), %xmm1

	# Load x[j]
	vmovsd (%r14, %r10, 8), %xmm2

	# Multiply and accumulate
	vmulpd %xmm1, %xmm2, %xmm1
	vaddpd %xmm1, %xmm0, %xmm0

	addq $1, %r10
	cmpq %r15, %r10
	jl .Linner

	# Store y[i]
	vmovsd %xmm0, (%rbx, %r15, 8)

	addq $1, %r15
	cmpq %r12, %r15
	jl .Louter

.Lend:
	popq %rbx
	popq %r12
	popq %r13
	popq %r14
	popq %r15
	popq %rbp
	ret
	.size trmv, .-trmv
