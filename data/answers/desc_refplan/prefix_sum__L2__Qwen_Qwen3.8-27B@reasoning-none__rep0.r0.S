	.text
	.globl prefix_sum
	.type prefix_sum, @function

prefix_sum:
	# rdi = n, rsi = a, rdx = out
	xorq %rax, %rax      # running sum = 0
	movq %rdi, %rcx      # rcx = i = 0
	jmp 1f

.Lloop_body:
	addq %rcx, %rcx
	addq %rcx, %rcx
	addq %rcx, %rcx      # rcx = i * 8
	movq (%rsi,%rcx), %r8
	addq %r8, %rax
	movq %rax, (%rdx,%rcx)

1:
	incq %rcx
	movq %rcx, %r8
	shr $3, %r8
	cmpq %rdi, %r8
	jl .Lloop_body

	ret

	.size prefix_sum, .-prefix_sum
