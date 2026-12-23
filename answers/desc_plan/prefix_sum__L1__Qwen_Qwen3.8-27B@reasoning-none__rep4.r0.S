	.text
	.globl prefix_sum
	.type prefix_sum, @function

prefix_sum:
	# prologue
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# rdi = n, rsi = a, rdx = out
	movq %rdi, %r12      # r12 = n
	movq %rsi, %r13      # r13 = a pointer
	movq %rdx, %r14      # r14 = out pointer
	xorq %r15, %r15      # r15 = running sum s = 0
	movq %r12, %rcx      # rcx = loop counter

.Loop:
	cmpq $0, %rcx
	jle .Lend_loop
	movq (%r13), %rax    # load a[i]
	addq %rax, %r15      # s = s + a[i]
	movq %r15, (%r14)   # out[i] = s
	addq $8, %r13        # a[i+1]
	addq $8, %r14        # out[i+1]
	decq %rcx
	jmp .Loop

.Lend_loop:
	# epilogue
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	ret

	.size prefix_sum, .-prefix_sum
