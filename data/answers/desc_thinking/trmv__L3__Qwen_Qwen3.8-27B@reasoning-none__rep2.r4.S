	.text
	.globl trmv
	.type trmv, @function

trmv:
	# System V x86-64 calling convention:
	# rdi = n
	# rsi = L
	# rdx = x
	# rcx = y

	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	movq %rdi, %r14      # r14 = n
	movq %rsi, %r15      # r15 = L
	movq %rdx, %rbx      # rbx = x
	movq %rcx, %r12      # r12 = y

	# i from n-1 down to 0
	movq %r14, %r13      # r13 = i
	decq %r13
	jl .Ldone

.Louter:
	pxor %xmm0, %xmm0    # accumulator = 0.0

	# row base = i * n
	movq %r13, %rax
	imulq %r14, %rax     # rax = i*n

	# j from 0 to i
	movq $0, %rcx         # rcx = j
	jmp .Lcheck_inner

.Linner:
	# index = rax + rcx
	movq %rax, %r11
	addq %rcx, %r11      # r11 = i*n + j

	# load L[i*n+j]
	movsd (%r15, %r11, 8), %xmm1
	# load x[j]
	movsd (%rbx, %rcx, 8), %xmm2
	# multiply and add
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0

	incq %rcx
.Lcheck_inner:
	cmpq %r13, %rcx
	jle .Linner

	# store y[i]
	movsd %xmm0, (%r12, %r13, 8)

	decq %r13
	jge .Louter

.Ldone:
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size trmv, .-trmv
