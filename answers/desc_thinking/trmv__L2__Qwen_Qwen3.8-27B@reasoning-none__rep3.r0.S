	.text
	.globl trmv
	.type trmv, @function

trmv:
	pushq %rbp
	movq %rsp, %rbp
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

	movq %r12, %r11   # i counter
	movq $0, %r10     # j counter

.Louter:
	# Compute y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]
	# r11 = i
	movq %r11, %rax
	mulq %r12
	movq %rax, %r9    # r9 = i*n (row offset)

	movq $0, %r10     # j = 0
	vxorpd %xmm0, %xmm0   # accumulator = 0

.Linner:
	# Load L[i*n + j]
	movq %r9, %rax
	addq %r10, %rax
	# %r13 = L, so address = L + rax
	vmovsd (%r13, %rax), %xmm1

	# Load x[j]
	vmovsd (%r14, %r10, 8), %xmm2

	# Multiply and accumulate
	vmulpd %xmm1, %xmm2, %xmm1
	vaddpd %xmm1, %xmm0, %xmm0

	addq $1, %r10
	cmpq %r11, %r10
	jle .Linner

	# Store y[i]
	vmovsd %xmm0, (%rbx, %r11, 8)

	addq $1, %r11
	cmpq %r12, %r11
	jl .Louter

.Lend:
	popq %rbx
	popq %r12
	popq %r13
	popq %r14
	popq %rbp
	ret
	.size trmv, .-trmv
